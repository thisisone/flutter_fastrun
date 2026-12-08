#include "window_position.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellscalingapi.h>

#include <memory>

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;
HWND g_hwnd = nullptr;

RECT WindowRect() {
  RECT r{};
  GetWindowRect(g_hwnd, &r);
  return r;
}

UINT MonitorDpi(HMONITOR monitor) {
  UINT x = 96, y = 96;
  if (FAILED(GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &x, &y))) {
    return 96;
  }
  return x;
}

// Moves the window's top-left to (x, y) without resizing or activating it.
// Returns whether the window's DPI changed (it moved to a monitor with a
// different scale), in which case Windows resizes it via WM_DPICHANGED.
EncodableValue MoveTo(int x, int y) {
  const UINT before = GetDpiForWindow(g_hwnd);
  const BOOL ok = SetWindowPos(g_hwnd, nullptr, x, y, 0, 0,
                               SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
  const UINT after = GetDpiForWindow(g_hwnd);
  return EncodableValue(EncodableMap{
      {EncodableValue("ok"), EncodableValue(ok != FALSE)},
      {EncodableValue("dpiChanged"), EncodableValue(before != after)},
  });
}

EncodableValue Failed() {
  return EncodableValue(EncodableMap{
      {EncodableValue("ok"), EncodableValue(false)},
      {EncodableValue("dpiChanged"), EncodableValue(false)},
  });
}

// True if the top strip of a window at (x, y) with the current size would be
// on some monitor, so the user can see it and drag it.
bool IsReachable(int x, int y) {
  const RECT r = WindowRect();
  const int width = r.right - r.left;
  const POINT points[] = {
      {x + width / 2, y + 16},
      {x + 40, y + 16},
      {x + width - 40, y + 16},
  };
  for (const POINT& p : points) {
    if (MonitorFromPoint(p, MONITOR_DEFAULTTONULL) != nullptr) return true;
  }
  return false;
}

EncodableValue CenterOnPrimary() {
  HMONITOR primary = MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO info{sizeof(info)};
  if (!GetMonitorInfo(primary, &info)) return Failed();
  // Size the window will have on the primary monitor (it is rescaled when the
  // DPI differs from the monitor it is on now).
  const RECT r = WindowRect();
  const double scale =
      static_cast<double>(MonitorDpi(primary)) / GetDpiForWindow(g_hwnd);
  const int width = static_cast<int>((r.right - r.left) * scale);
  const int height = static_cast<int>((r.bottom - r.top) * scale);
  const RECT& work = info.rcWork;
  const int x = work.left + ((work.right - work.left) - width) / 2;
  const int y = work.top + ((work.bottom - work.top) - height) / 2;
  return MoveTo(x, y);
}

void FitToWorkArea() {
  HMONITOR monitor = MonitorFromWindow(g_hwnd, MONITOR_DEFAULTTONEAREST);
  MONITORINFO info{sizeof(info)};
  if (!GetMonitorInfo(monitor, &info)) return;
  const RECT r = WindowRect();
  const RECT& work = info.rcWork;
  int x = r.left, y = r.top;
  if (r.right > work.right) x -= r.right - work.right;
  if (r.bottom > work.bottom) y -= r.bottom - work.bottom;
  if (x < work.left) x = work.left;
  if (y < work.top) y = work.top;
  if (x != r.left || y != r.top) MoveTo(x, y);
}

bool ReadXY(const EncodableValue* args, int* x, int* y) {
  const auto* map = std::get_if<EncodableMap>(args);
  if (map == nullptr) return false;
  auto ix = map->find(EncodableValue("x"));
  auto iy = map->find(EncodableValue("y"));
  if (ix == map->end() || iy == map->end()) return false;
  *x = static_cast<int>(ix->second.LongValue());
  *y = static_cast<int>(iy->second.LongValue());
  return true;
}

}  // namespace

void RegisterWindowPositionChannel(flutter::BinaryMessenger* messenger,
                                   HWND hwnd) {
  g_hwnd = hwnd;
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "fastrun/window",
      &flutter::StandardMethodCodec::GetInstance());

  g_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const std::string& method = call.method_name();
        int x = 0, y = 0;
        if (method == "getPosition") {
          const RECT r = WindowRect();
          result->Success(EncodableValue(EncodableList{
              EncodableValue(static_cast<int>(r.left)),
              EncodableValue(static_cast<int>(r.top))}));
        } else if (method == "restore") {
          if (!ReadXY(call.arguments(), &x, &y) || !IsReachable(x, y)) {
            result->Success(Failed());
          } else {
            result->Success(MoveTo(x, y));
          }
        } else if (method == "setPosition") {
          if (!ReadXY(call.arguments(), &x, &y)) {
            result->Error("bad_args", "x and y are required");
          } else {
            result->Success(MoveTo(x, y));
          }
        } else if (method == "centerOnPrimary") {
          result->Success(CenterOnPrimary());
        } else if (method == "startDrag") {
          // Hand the mouse to the system move loop, as if the user dragged a
          // title bar. Returns when the button is released.
          result->Success();
          ReleaseCapture();
          SendMessage(g_hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
        } else if (method == "fitToWorkArea") {
          FitToWorkArea();
          result->Success();
        } else {
          result->NotImplemented();
        }
      });
}
