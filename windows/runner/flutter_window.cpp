#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "launcher_hook.h"
#include "tray_icon.h"
#include "utils.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

namespace {

// 使用 DWM 的亚克力/模糊效果，让窗口背后的桌面呈现毛玻璃效果。
enum AccentState {
  kAccentDisabled = 0,
  kAccentEnableBlurBehind = 3,
  kAccentEnableAcrylicBlurBehind = 4,
};

struct AccentPolicy {
  int accent_state = kAccentDisabled;
  int accent_flags = 0;
  int gradient_color = 0;
  int animation_id = 0;
};

struct WindowCompositionAttributeData {
  int attribute = 0;
  void* data = nullptr;
  size_t size_of_data = 0;
};

using SetWindowCompositionAttributeFn =
    BOOL(WINAPI*)(HWND, WindowCompositionAttributeData*);

void ApplyWindowBlur(HWND hwnd, double radius) {
  HMODULE user32 = GetModuleHandleW(L"user32.dll");
  if (user32 == nullptr) {
    return;
  }
  auto setter = reinterpret_cast<SetWindowCompositionAttributeFn>(
      GetProcAddress(user32, "SetWindowCompositionAttribute"));
  if (setter == nullptr) {
    return;
  }

  AccentPolicy policy;
  if (radius >= 1) {
    policy.accent_state = radius >= 12 ? kAccentEnableAcrylicBlurBehind
                                       : kAccentEnableBlurBehind;
    policy.accent_flags = 2;
    // AABBGGRR：深色半透明底色，数值越大背景越朦胧。
    int alpha = 0x66 + static_cast<int>(radius * 2.2);
    if (alpha > 0xFF) alpha = 0xFF;
    policy.gradient_color = (alpha << 24) | 0x001F1F24;
  }
  WindowCompositionAttributeData data;
  data.attribute = 19;  // WCA_ACCENT_POLICY
  data.data = &policy;
  data.size_of_data = sizeof(policy);
  setter(hwnd, &data);
}

// 截取窗口当前所在屏幕区域（调用时窗口应处于隐藏状态），保存为 BMP 供
// 启动台作为毛玻璃背景。相比 DWM 亚克力，这在 Flutter 不透明表面下也能生效。
std::wstring CaptureBackdrop(HWND hwnd) {
  RECT rect = {};
  if (!GetWindowRect(hwnd, &rect)) {
    return L"";
  }
  const int width = rect.right - rect.left;
  const int height = rect.bottom - rect.top;
  if (width <= 0 || height <= 0) {
    return L"";
  }

  HDC screen = GetDC(nullptr);
  if (screen == nullptr) {
    return L"";
  }
  HDC memory = CreateCompatibleDC(screen);
  HBITMAP bitmap = CreateCompatibleBitmap(screen, width, height);
  if (memory == nullptr || bitmap == nullptr) {
    if (memory) DeleteDC(memory);
    if (bitmap) DeleteObject(bitmap);
    ReleaseDC(nullptr, screen);
    return L"";
  }

  HGDIOBJ previous = SelectObject(memory, bitmap);
  BitBlt(memory, 0, 0, width, height, screen, rect.left, rect.top,
         SRCCOPY | CAPTUREBLT);

  const int stride = ((width * 3 + 3) / 4) * 4;
  std::vector<BYTE> pixels(static_cast<size_t>(stride) * height);

  BITMAPINFO info = {};
  info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
  info.bmiHeader.biWidth = width;
  info.bmiHeader.biHeight = -height;
  info.bmiHeader.biPlanes = 1;
  info.bmiHeader.biBitCount = 24;
  info.bmiHeader.biCompression = BI_RGB;
  info.bmiHeader.biSizeImage = static_cast<DWORD>(pixels.size());
  GetDIBits(memory, bitmap, 0, height, pixels.data(), &info, DIB_RGB_COLORS);

  SelectObject(memory, previous);
  DeleteObject(bitmap);
  DeleteDC(memory);
  ReleaseDC(nullptr, screen);

  wchar_t temp_dir[MAX_PATH] = {};
  if (GetTempPathW(MAX_PATH, temp_dir) == 0) {
    return L"";
  }
  const std::wstring file =
      std::wstring(temp_dir) + L"startforge-backdrop.bmp";
  HANDLE handle = CreateFileW(file.c_str(), GENERIC_WRITE, 0, nullptr,
                              CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (handle == INVALID_HANDLE_VALUE) {
    return L"";
  }

  BITMAPFILEHEADER header = {};
  header.bfType = 0x4D42;
  header.bfOffBits = sizeof(BITMAPFILEHEADER) + sizeof(BITMAPINFOHEADER);
  header.bfSize = header.bfOffBits + static_cast<DWORD>(pixels.size());

  DWORD written = 0;
  WriteFile(handle, &header, sizeof(header), &written, nullptr);
  WriteFile(handle, &info.bmiHeader, sizeof(BITMAPINFOHEADER), &written,
            nullptr);
  WriteFile(handle, pixels.data(), static_cast<DWORD>(pixels.size()), &written,
            nullptr);
  CloseHandle(handle);
  return file;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  launcher_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "startforge/launcher",
          &flutter::StandardMethodCodec::GetInstance());
  LauncherHook::Instance().Install(GetHandle());
  TrayIcon::Instance().Install(GetHandle());

  launcher_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "quit") {
          TrayIcon::Instance().Uninstall();
          allow_close_ = true;
          PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
          result->Success();
          return;
        }
        if (call.method_name() == "setLauncherVisible") {
          const auto* visible = std::get_if<bool>(call.arguments());
          LauncherHook::Instance().SetLauncherVisible(visible != nullptr && *visible);
          result->Success();
          return;
        }
        if (call.method_name() == "setWindowBlur") {
          const auto* radius = std::get_if<double>(call.arguments());
          ApplyWindowBlur(GetHandle(), radius == nullptr ? 0 : *radius);
          result->Success();
          return;
        }
        if (call.method_name() == "captureBackdrop") {
          const std::wstring path = CaptureBackdrop(GetHandle());
          if (path.empty()) {
            result->Success();
          } else {
            result->Success(
                flutter::EncodableValue(Utf8FromUtf16(path.c_str())));
          }
          return;
        }
        result->NotImplemented();
      });

  theme_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "startforge/theme",
          &flutter::StandardMethodCodec::GetInstance());
  theme_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setDark") {
          const bool* dark = std::get_if<bool>(call.arguments());
          BOOL value = (dark != nullptr && *dark) ? TRUE : FALSE;
          DwmSetWindowAttribute(GetHandle(), DWMWA_USE_IMMERSIVE_DARK_MODE,
                                &value, sizeof(value));
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  TrayIcon::Instance().Uninstall();
  LauncherHook::Instance().Uninstall();
  theme_channel_.reset();
  launcher_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kLauncherToggleMessage) {
    if (launcher_channel_) {
      auto source = std::make_unique<flutter::EncodableValue>(
          static_cast<int32_t>(wparam));
      launcher_channel_->InvokeMethod("toggle", std::move(source));
    }
    return 0;
  }

  if (message == kLauncherOutsideMessage) {
    if (launcher_channel_) {
      launcher_channel_->InvokeMethod("outsideClick", nullptr);
    }
    return 0;
  }

  if (message == TrayIcon::kTrayMessage) {
    TrayIcon::Instance().HandleMessage(lparam);
    return 0;
  }

  if (message == TrayIcon::kShowManagerMessage) {
    if (launcher_channel_) {
      launcher_channel_->InvokeMethod("showManager", nullptr);
    }
    return 0;
  }

  if (message == TrayIcon::kExitMessage) {
    TrayIcon::Instance().Uninstall();
    allow_close_ = true;
    PostMessageW(hwnd, WM_CLOSE, 0, 0);
    return 0;
  }

  // 关闭按钮只隐藏窗口，进程继续驻留托盘，Win 键钩子也保持生效。
  if (message == WM_CLOSE && !allow_close_) {
    ShowWindow(hwnd, SW_HIDE);
    if (launcher_channel_) {
      launcher_channel_->InvokeMethod("windowHidden", nullptr);
    }
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
