#ifndef RUNNER_LAUNCHER_HOOK_H_
#define RUNNER_LAUNCHER_HOOK_H_

#include <windows.h>

#include <mutex>

// 安装全局钩子，拦截 Windows 键（单独按下，不带组合键）与原生开始菜单，
// 改为唤起 StartForge 自制启动台。
class LauncherHook {
 public:
  static LauncherHook& Instance();

  // 安装全局钩子，拦截 Windows 键（单独按下，不带组合键）与原生开始菜单，
  // 必须在拥有消息循环的线程上调用。
  void Install(HWND host);
  void Uninstall();

  // 启动台是否在前台：用于检测「点击启动台外部」。
  void SetLauncherVisible(bool visible) {
    launcher_visible_ = visible;
    if (visible) start_pending_ = false;
  }

 private:
  LauncherHook() = default;
  ~LauncherHook() = default;
  LauncherHook(const LauncherHook&) = delete;
  LauncherHook& operator=(const LauncherHook&) = delete;

  static LRESULT CALLBACK KeyboardProc(int code, WPARAM wparam, LPARAM lparam);
  static LRESULT CALLBACK MouseProc(int code, WPARAM wparam, LPARAM lparam);
  static void CALLBACK WinEventProc(HWINEVENTHOOK hook, DWORD event, HWND hwnd,
                                    LONG id_object, LONG id_child,
                                    DWORD event_thread, DWORD event_time);

  // 开始按钮位置由后台线程通过 UI Automation 定时刷新，
  // 鼠标钩子据此吞掉点击，原生开始菜单就不会弹出来。
  static void RefreshStartButtonThread();
  bool StartButtonRect(RECT* rect);

  // source: 1 = Win 键，2 = 点击开始按钮/原生开始菜单
  void Trigger(int source);

  HWND host_ = nullptr;
  HHOOK keyboard_hook_ = nullptr;
  HHOOK mouse_hook_ = nullptr;
  HWINEVENTHOOK winevent_hook_ = nullptr;
  HWINEVENTHOOK foreground_hook_ = nullptr;
  bool launcher_visible_ = false;
  bool win_down_ = false;      // 物理 Win 键是否按下
  bool win_injected_ = false;  // 是否已向系统注入 Win 按下（Win 组合键）
  WORD win_vk_ = VK_LWIN;      // 当前按下的 Win 键
  ULONGLONG last_trigger_ = 0;
  ULONGLONG last_combo_ = 0;   // 最近一次 Win 组合键，避免误伤 Win+X 等系统菜单
  std::mutex start_rect_mutex_;
  RECT start_rect_ = {};
  bool start_rect_ready_ = false;
  bool refresh_started_ = false;
  bool start_down_ = false;     // 开始按钮按下已被吞掉，抬起也要一起吞掉
  bool start_pending_ = false;  // 已请求切换启动台，但还没看到它出现
};

// 发送给宿主窗口，请求切换启动台。
constexpr UINT kLauncherToggleMessage = WM_APP + 0x51;

// 启动台可见时点击了窗口外部。
constexpr UINT kLauncherOutsideMessage = WM_APP + 0x56;

#endif  // RUNNER_LAUNCHER_HOOK_H_
