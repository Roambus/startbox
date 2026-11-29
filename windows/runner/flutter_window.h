#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // 开机自启时静默驻留托盘，不显示窗口。
  void SetStartHidden(bool hidden) { start_hidden_ = hidden; }

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // 原生开始菜单拦截 → Flutter 启动台。
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      launcher_channel_;

  // Flutter 深浅色 → DWM 边框主题。
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      theme_channel_;

  // 点击关闭按钮时默认隐藏到托盘，只有托盘「退出」才真正结束进程。
  bool allow_close_ = false;

  // 启动时不展示窗口（开机自启）。
  bool start_hidden_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
