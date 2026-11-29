#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>

#include <optional>
#include <utility>
#include <variant>

#include "flutter/generated_plugin_registrant.h"
#include "launcher_hook.h"
#include "tray_icon.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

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
