#include "launcher_hook.h"

#include <oleauto.h>
#include <uiautomation.h>

#include <string.h>

#include <string>
#include <thread>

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

// 原生开始菜单是 UWP 界面，直接隐藏窗口，确保它在启动台出现前不会闪出来。
void SuppressStartMenu(HWND start_menu) {
  ShowWindow(start_menu, SW_HIDE);
}

// 枚举并隐藏当前已经出现的原生开始菜单（钩子失效时的兜底）。
BOOL CALLBACK HideStartMenuProc(HWND hwnd, LPARAM lparam) {
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (pid != 0 && IsStartMenuProcess(pid)) {
    SuppressStartMenu(hwnd);
    *reinterpret_cast<bool*>(lparam) = true;
  }
  return TRUE;
}

void HideStartMenuWindows() {
  bool hidden = false;
  EnumWindows(HideStartMenuProc, reinterpret_cast<LPARAM>(&hidden));
}

// 通过 UI Automation 找到任务栏上的「开始」按钮位置。
// Win11 的任务栏是 XAML 实现，没有可枚举的子窗口，只能走 UIA。
bool FindStartButtonRect(RECT* out) {
  static const CLSID kAutomationClsid = {
      0xff48dba4, 0x60ef, 0x4201, {0xaa, 0x87, 0x54, 0x10, 0x3e, 0xef, 0x59, 0x4e}};
  static const IID kAutomationIid = {
      0x30cbe57d, 0xd9d0, 0x452a, {0xab, 0x13, 0x7a, 0xc5, 0xac, 0x48, 0x25, 0xee}};
  IUIAutomation* automation = nullptr;
  if (FAILED(CoCreateInstance(kAutomationClsid, nullptr, CLSCTX_INPROC_SERVER,
                              kAutomationIid,
                              reinterpret_cast<void**>(&automation))) ||
      automation == nullptr) {
    return false;
  }

  bool ok = false;
  HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
  IUIAutomationElement* root = nullptr;
  if (tray != nullptr &&
      SUCCEEDED(automation->ElementFromHandle(tray, &root)) && root != nullptr) {
    VARIANT value;
    VariantInit(&value);
    value.vt = VT_BSTR;
    value.bstrVal = SysAllocString(L"StartButton");
    IUIAutomationCondition* condition = nullptr;
    if (value.bstrVal != nullptr &&
        SUCCEEDED(automation->CreatePropertyCondition(
            UIA_AutomationIdPropertyId, value, &condition)) &&
        condition != nullptr) {
      IUIAutomationElement* button = nullptr;
      if (SUCCEEDED(root->FindFirst(TreeScope_Descendants, condition, &button)) &&
          button != nullptr) {
        RECT rect = {};
        if (SUCCEEDED(button->get_CurrentBoundingRectangle(&rect)) &&
            rect.right > rect.left && rect.bottom > rect.top) {
          *out = rect;
          ok = true;
        }
        button->Release();
      }
      condition->Release();
    }
    VariantClear(&value);
    root->Release();
  }
  automation->Release();
  return ok;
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
  if (!mouse_hook_) {
    mouse_hook_ = SetWindowsHookExW(WH_MOUSE_LL, MouseProc,
                                    GetModuleHandleW(nullptr), 0);
  }
  if (!winevent_hook_) {
    winevent_hook_ = SetWinEventHook(
        EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW, nullptr, WinEventProc, 0, 0,
        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
  }
  if (!foreground_hook_) {
    // 点击任务栏「开始」按钮不会产生按键事件，只能靠前台窗口变化来识别。
    foreground_hook_ = SetWinEventHook(
        EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr, WinEventProc,
        0, 0, WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
  }
  if (!refresh_started_) {
    refresh_started_ = true;
    std::thread(RefreshStartButtonThread).detach();
  }
}

void LauncherHook::RefreshStartButtonThread() {
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) {
    return;
  }
  LauncherHook& self = Instance();
  while (true) {
    RECT rect = {};
    if (FindStartButtonRect(&rect)) {
      std::lock_guard<std::mutex> lock(self.start_rect_mutex_);
      self.start_rect_ = rect;
      self.start_rect_ready_ = true;
    }
    Sleep(4000);
  }
}

bool LauncherHook::StartButtonRect(RECT* rect) {
  std::lock_guard<std::mutex> lock(start_rect_mutex_);
  if (!start_rect_ready_) {
    return false;
  }
  *rect = start_rect_;
  return true;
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
  if (mouse_hook_) {
    UnhookWindowsHookEx(mouse_hook_);
    mouse_hook_ = nullptr;
  }
  if (winevent_hook_) {
    UnhookWinEvent(winevent_hook_);
    winevent_hook_ = nullptr;
  }
  if (foreground_hook_) {
    UnhookWinEvent(foreground_hook_);
    foreground_hook_ = nullptr;
  }
  host_ = nullptr;
  launcher_visible_ = false;
  win_down_ = false;
  win_injected_ = false;
  win_vk_ = VK_LWIN;
}

void LauncherHook::Trigger(int source) {
  const ULONGLONG now = GetTickCount64();
  if (now - last_trigger_ < 300) {
    return;
  }
  last_trigger_ = now;
  // 无论钩子是否成功吞掉按键，都先把已经弹出的原生开始菜单藏起来。
  HideStartMenuWindows();
  if (host_) {
    PostMessageW(host_, kLauncherToggleMessage, static_cast<WPARAM>(source), 0);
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
        self.Trigger(1);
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
    self.last_combo_ = GetTickCount64();
    SendKey(static_cast<WORD>(info->vkCode), key_down, IsExtended(info));
    return 1;
  }

  return CallNextHookEx(nullptr, code, wparam, lparam);
}

LRESULT CALLBACK LauncherHook::MouseProc(int code, WPARAM wparam,
                                         LPARAM lparam) {
  LauncherHook& self = Instance();
  if (code == HC_ACTION && self.host_ != nullptr) {
    const auto* info = reinterpret_cast<MSLLHOOKSTRUCT*>(lparam);
    const POINT pt = info->pt;
    if (wparam == WM_LBUTTONDOWN) {
      RECT start = {};
      if (self.StartButtonRect(&start) && pt.x >= start.left &&
          pt.x < start.right && pt.y >= start.top && pt.y < start.bottom) {
        if (self.start_pending_ && !self.launcher_visible_) {
          // 上一次切换后启动台没出现，这次放行，至少保证原生开始菜单可用。
          self.start_pending_ = false;
          return CallNextHookEx(self.mouse_hook_, code, wparam, lparam);
        }
        // 按下与抬起都吞掉：任务栏不会激活开始菜单，改为切换启动台。
        self.start_pending_ = true;
        self.start_down_ = true;
        self.last_combo_ = GetTickCount64();
        self.Trigger(2);
        return 1;
      }
    } else if (self.start_down_ &&
               (wparam == WM_LBUTTONUP || wparam == WM_LBUTTONDBLCLK)) {
      if (wparam == WM_LBUTTONUP) {
        self.start_down_ = false;
      }
      return 1;
    }
    if (self.launcher_visible_ && wparam == WM_LBUTTONDOWN) {
      RECT rect = {};
      if (GetWindowRect(self.host_, &rect)) {
        const bool inside = pt.x >= rect.left && pt.x < rect.right &&
                            pt.y >= rect.top && pt.y < rect.bottom;
        if (!inside) {
          PostMessageW(self.host_, kLauncherOutsideMessage, 0, 0);
        }
      }
    }
  }
  return CallNextHookEx(self.mouse_hook_, code, wparam, lparam);
}

void CALLBACK LauncherHook::WinEventProc(HWINEVENTHOOK /*hook*/, DWORD event,
                                         HWND hwnd, LONG /*id_object*/,
                                         LONG /*id_child*/,
                                         DWORD /*event_thread*/,
                                         DWORD /*event_time*/) {
  if (hwnd == nullptr) {
    return;
  }
  LauncherHook& self = Instance();

  if (event == EVENT_SYSTEM_FOREGROUND) {
    DWORD pid = 0;
    GetWindowThreadProcessId(hwnd, &pid);
    if (pid == 0 || !IsStartMenuProcess(pid)) {
      return;
    }
    // 点击开始按钮/搜索框时，原生菜单会成为前台窗口；立即隐藏并唤起启动台。
    SuppressStartMenu(hwnd);
    if (GetTickCount64() - self.last_combo_ >= 600) {
      self.Trigger(2);
    }
    return;
  }

  if (event != EVENT_OBJECT_SHOW) {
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
  // 只负责熄灭已经闪出来的原生菜单，唤起由前台事件统一处理，避免重复切换。
  SuppressStartMenu(hwnd);
}
