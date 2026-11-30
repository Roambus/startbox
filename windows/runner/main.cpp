#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  bool start_hidden = false;
  bool elevated_launch = false;
  for (const auto& argument : command_line_arguments) {
    if (argument == "--background") {
      start_hidden = true;
    } else if (argument == "--elevated") {
      elevated_launch = true;
    }
  }

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // 单实例：已有实例在运行时，只唤醒它的主界面并退出，避免启动台/托盘出现多份。
  HANDLE instance_mutex =
      ::CreateMutexW(nullptr, TRUE, L"Local\\StartForge-SingleInstance");
  if (instance_mutex != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    // 提权实例是由非管理员实例通过 UAC 拉起的，此时原实例还没执行到 exit()，
    // 依然持有互斥体。若直接当成重复启动退出，原实例随后也会退出，结果两个
    // 进程都不存在（表现为双击没反应）。所以提权启动时先等原实例释放互斥体，
    // 只有超时才视为真正的重复启动。
    bool take_over = false;
    if (elevated_launch) {
      DWORD wait = ::WaitForSingleObject(instance_mutex, 8000);
      take_over = wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED;
    }
    if (!take_over) {
      // 已有实例可能还在启动，窗口要过一会儿才出现，稍作重试再判定。
      HWND existing = nullptr;
      for (int i = 0; i < 30 && existing == nullptr; ++i) {
        existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", nullptr);
        if (existing == nullptr) {
          ::Sleep(100);
        }
      }
      if (existing != nullptr) {
        ::PostMessageW(existing, WM_APP + 0x54, 0, 0);
        ::SetForegroundWindow(existing);
      }
      ::CloseHandle(instance_mutex);
      return EXIT_SUCCESS;
    }
  }

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"startforge", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetStartHidden(start_hidden);
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
