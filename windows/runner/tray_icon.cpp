#include "tray_icon.h"

#include <strsafe.h>

#include "launcher_hook.h"
#include "resource.h"

namespace {
HMENU BuildMenu() {
  HMENU menu = CreatePopupMenu();
  AppendMenuW(menu, MF_STRING, 1, L"打开主界面");
  AppendMenuW(menu, MF_STRING, 2, L"打开启动台");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, 3, L"退出 StartForge");
  return menu;
}
}  // namespace

TrayIcon& TrayIcon::Instance() {
  static TrayIcon tray;
  return tray;
}

void TrayIcon::Install(HWND host) {
  if (host == nullptr) {
    return;
  }
  host_ = host;
  if (icon_ == nullptr) {
    icon_ = static_cast<HICON>(LoadImageW(
        GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
        GetSystemMetrics(SM_CXSMICON), GetSystemMetrics(SM_CYSMICON), 0));
    if (icon_ == nullptr) {
      icon_ = LoadIconW(nullptr, IDI_APPLICATION);
    }
  }

  data_.cbSize = sizeof(NOTIFYICONDATAW);
  data_.hWnd = host;
  data_.uID = 1;
  data_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data_.uCallbackMessage = kTrayMessage;
  data_.hIcon = icon_;
  StringCchCopyW(data_.szTip, ARRAYSIZE(data_.szTip), L"StartForge");

  Shell_NotifyIconW(installed_ ? NIM_MODIFY : NIM_ADD, &data_);
  installed_ = true;
}

void TrayIcon::Uninstall() {
  if (!installed_) {
    return;
  }
  Shell_NotifyIconW(NIM_DELETE, &data_);
  installed_ = false;
  host_ = nullptr;
}

void TrayIcon::HandleMessage(LPARAM lparam) {
  if (host_ == nullptr) {
    return;
  }
  switch (static_cast<UINT>(lparam)) {
    case WM_LBUTTONUP:
    case WM_LBUTTONDBLCLK:
      PostMessageW(host_, kShowManagerMessage, 0, 0);
      break;
    case WM_RBUTTONUP:
    case WM_CONTEXTMENU:
      ShowMenu(host_);
      break;
    default:
      break;
  }
}

void TrayIcon::ShowMenu(HWND host) {
  HMENU menu = BuildMenu();
  POINT cursor = {};
  GetCursorPos(&cursor);

  // 必须先置前，否则菜单不会因为点击别处而关闭。
  SetForegroundWindow(host);
  const UINT command = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, cursor.x, cursor.y,
      0, host, nullptr);
  DestroyMenu(menu);
  PostMessageW(host, WM_NULL, 0, 0);

  switch (command) {
    case 1:
      PostMessageW(host, kShowManagerMessage, 0, 0);
      break;
    case 2:
      PostMessageW(host, kLauncherToggleMessage, 0, 0);
      break;
    case 3:
      PostMessageW(host, kExitMessage, 0, 0);
      break;
    default:
      break;
  }
}
