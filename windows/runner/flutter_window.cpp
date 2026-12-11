#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "folder_picker.h"
#include "instance_handoff.h"
#include "startup_task.h"
#include "window_position.h"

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
  RegisterStartupTaskChannel(flutter_controller_->engine()->messenger());
  RegisterInstanceChannel(flutter_controller_->engine()->messenger());
  RegisterFolderPickerChannel(flutter_controller_->engine()->messenger(),
                              GetHandle());
  RegisterWindowPositionChannel(flutter_controller_->engine()->messenger(),
                                GetHandle());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // FastRun starts hidden in the tray. The Dart side shows the window
  // (via window_manager) when the global hotkey is pressed.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  // A newer FastRun started: let Dart save and exit.
  if (message == QuitRequestMessage()) {
    NotifyQuitRequested();
    return 0;
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
