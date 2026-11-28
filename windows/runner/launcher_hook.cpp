#include "launcher_hook.h"

#include <string.h>

#include <string>

namespace {

bool IsInjected(const KBDLLHOOKSTRUCT* info) {
  return (info->flags & LLKHF_INJECTED) != 0;
}

bool IsExtended(const KBDLLHOOKSTRUCT* info) {
  return (info->flags & LLKHF_EXTENDED) != 0;
}

// 向系统补发按键（带 LLKHF_INJECTED 标记，钩子遇到时会直接放行）。
void SendKey(WORD vk, bool down, bool extended) {
  INPUT input = {};
  input.type = INPUT_KEYBOARD;
  input.ki.wVk = vk;
  input.ki.wScan = static_cast<WORD>(MapVirtualKeyW(vk, MAPVK_VK_TO_VSC));
  input.ki.dwFlags = down ? 0 : KEYEVENTF_KEYUP;
  if (extended) {
    input.ki.dwFlags |= KEYEVENTF_EXTENDEDKEY;
  }
  SendInput(1, &input, sizeof(INPUT));
}

bool IsStartMenuProcess(DWORD pid) {
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) {
    return false;
  }
  wchar_t path[MAX_PATH * 4] = {};
  DWORD size = static_cast<DWORD>(MAX_PATH * 4);
  bool match = false;
  if (QueryFullProcessImageNameW(process, 0, path, &size)) {
    std::wstring name(path, size);
    const size_t slash = name.find_last_of(L"\\/");
    if (slash != std::wstring::npos) {
      name = name.substr(slash + 1);
    }
    match = _wcsicmp(name.c_str(), L"StartMenuExperienceHost.exe") == 0;
  }
  CloseHandle(process);
  return match;
}

// 开始菜单是 UWP 界面，PostMessage 收效甚微；让它获得焦点后模拟 Esc 关闭。
void DismissStartMenu(HWND start_menu) {
  if (!SetForegroundWindow(start_menu)) {
    return;
  }
  // 如果焦点没有真正切换，发送 Esc 可能误伤其他窗口。
  if (GetForegroundWindow() != start_menu) {
    return;
  }
  INPUT inputs[2] = {};
  inputs[0].type = INPUT_KEYBOARD;
  inputs[0].ki.wVk = VK_ESCAPE;
  inputs[1].type = INPUT_KEYBOARD;
  inputs[1].ki.wVk = VK_ESCAPE;
  inputs[1].ki.dwFlags = KEYEVENTF_KEYUP;
  SendInput(2, inputs, sizeof(INPUT));
}

}  // namespace

LauncherHook& LauncherHook::Instance() {
  static LauncherHook hook;
  return hook;
}

void LauncherHook::Install(HWND host) {
  host_ = host;
  if (!keyboard_hook_) {
    keyboard_hook_ = SetWindowsHookExW(WH_KEYBOARD_LL, KeyboardProc,
                                       GetModuleHandleW(nullptr), 0);
  }
  if (!winevent_hook_) {
    winevent_hook_ = SetWinEventHook(
        EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW, nullptr, WinEventProc, 0, 0,
        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
  }
}

void LauncherHook::Uninstall() {
  // 若退出时还留有补发的 Win 按下，先释放，避免系统误认为 Win 键卡住。
  if (win_injected_) {
    SendKey(win_vk_, false, win_vk_ == VK_RWIN);
    win_injected_ = false;
  }
  if (keyboard_hook_) {
    UnhookWindowsHookEx(keyboard_hook_);
    keyboard_hook_ = nullptr;
  }
  if (winevent_hook_) {
    UnhookWinEvent(winevent_hook_);
    winevent_hook_ = nullptr;
  }
  host_ = nullptr;
  win_down_ = false;
  win_injected_ = false;
  win_vk_ = VK_LWIN;
}

void LauncherHook::Trigger() {
  const ULONGLONG now = GetTickCount64();
  if (now - last_trigger_ < 350) {
    return;
  }
  last_trigger_ = now;
  if (host_) {
    PostMessageW(host_, kLauncherToggleMessage, 0, 0);
  }
}

LRESULT CALLBACK LauncherHook::KeyboardProc(int code, WPARAM wparam,
                                            LPARAM lparam) {
  if (code != HC_ACTION) {
    return CallNextHookEx(nullptr, code, wparam, lparam);
  }
  auto* info = reinterpret_cast<KBDLLHOOKSTRUCT*>(lparam);
  // 自己补发的按键直接放行，避免递归。
  if (IsInjected(info)) {
    return CallNextHookEx(nullptr, code, wparam, lparam);
  }

  LauncherHook& self = Instance();
  const bool key_down = (wparam == WM_KEYDOWN || wparam == WM_SYSKEYDOWN);
  const bool key_up = (wparam == WM_KEYUP || wparam == WM_SYSKEYUP);
  const bool win_key = (info->vkCode == VK_LWIN || info->vkCode == VK_RWIN);

  if (win_key) {
    if (key_down) {
      if (!self.win_down_) {
        self.win_down_ = true;
        self.win_injected_ = false;
        self.win_vk_ = static_cast<WORD>(info->vkCode);
      }
      // 吞掉 Win 键按下（包括自动重复），系统就不会弹出开始菜单。
      return 1;
    }
    if (key_up && self.win_down_) {
      self.win_down_ = false;
      if (self.win_injected_) {
        // Win 组合键：补发 Win 抬起，保持系统按键状态一致。
        SendKey(self.win_vk_, false, self.win_vk_ == VK_RWIN);
        self.win_injected_ = false;
      } else {
        // 单独按下并松开：唤起自制启动台。
        self.Trigger();
      }
      return 1;
    }
    return CallNextHookEx(nullptr, code, wparam, lparam);
  }

  if (self.win_down_ && (key_down || key_up)) {
    // Win 组合键：先给系统补一个 Win 按下，再把当前按键原样重放，
    // 这样 Win+E、Win+Shift+S 等系统快捷键不受影响。
    if (key_down && !self.win_injected_) {
      self.win_injected_ = true;
      SendKey(self.win_vk_, true, self.win_vk_ == VK_RWIN);
    }
    SendKey(static_cast<WORD>(info->vkCode), key_down, IsExtended(info));
    return 1;
  }

  return CallNextHookEx(nullptr, code, wparam, lparam);
}

void CALLBACK LauncherHook::WinEventProc(HWINEVENTHOOK /*hook*/, DWORD event,
                                         HWND hwnd, LONG /*id_object*/,
                                         LONG /*id_child*/,
                                         DWORD /*event_thread*/,
                                         DWORD /*event_time*/) {
  if (event != EVENT_OBJECT_SHOW || hwnd == nullptr) {
    return;
  }
  if (GetAncestor(hwnd, GA_ROOT) != hwnd) {
    return;
  }
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (pid == 0 || !IsStartMenuProcess(pid)) {
    return;
  }
  LauncherHook& self = Instance();
  self.Trigger();
  DismissStartMenu(hwnd);
}
