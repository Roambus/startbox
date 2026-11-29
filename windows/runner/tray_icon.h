#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <shellapi.h>

// 任务栏通知区域（托盘）图标：左键打开管理器，右键提供菜单。
class TrayIcon {
 public:
  static TrayIcon& Instance();

  void Install(HWND host);
  void Uninstall();
  void HandleMessage(LPARAM lparam);

  // 托盘回调消息（发送给宿主窗口）。
  static constexpr UINT kTrayMessage = WM_APP + 0x53;
  // 请求打开管理器主界面。
  static constexpr UINT kShowManagerMessage = WM_APP + 0x54;
  // 请求退出进程。
  static constexpr UINT kExitMessage = WM_APP + 0x55;

 private:
  TrayIcon() = default;
  ~TrayIcon() = default;
  TrayIcon(const TrayIcon&) = delete;
  TrayIcon& operator=(const TrayIcon&) = delete;

  void ShowMenu(HWND host);

  HWND host_ = nullptr;
  HICON icon_ = nullptr;
  bool installed_ = false;
  NOTIFYICONDATAW data_{};
};

#endif  // RUNNER_TRAY_ICON_H_
