#ifndef RUNNER_WINDOW_POSITION_H_
#define RUNNER_WINDOW_POSITION_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Registers the "fastrun/window" method channel.
// Positions are physical screen pixels (top-left of the window), so they stay
// correct across monitors with different scaling.
//
//   getPosition            -> [x, y]
//   restore {x, y}         -> {ok, dpiChanged}  ok=false if (x, y) is off-screen
//   centerOnPrimary        -> {ok, dpiChanged}  center on the primary monitor
//   setPosition {x, y}     -> {ok, dpiChanged}
//   fitToWorkArea          -> null  move the window fully inside its monitor
//   startDrag              -> null  start moving the window with the mouse
//                                   (call while the left button is down)
void RegisterWindowPositionChannel(flutter::BinaryMessenger* messenger,
                                   HWND hwnd);

#endif  // RUNNER_WINDOW_POSITION_H_
