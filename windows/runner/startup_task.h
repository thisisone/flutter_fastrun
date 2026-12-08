#ifndef RUNNER_STARTUP_TASK_H_
#define RUNNER_STARTUP_TASK_H_

#include <flutter/binary_messenger.h>

// Registers the "fastrun/startup" method channel.
// It controls the MSIX StartupTask (Windows.ApplicationModel.StartupTask),
// which only works when the app runs with package identity (MSIX install).
//
// Methods (all return the resulting state string):
//   getState -> "disabled" | "disabledByUser" | "enabled" |
//               "disabledByPolicy" | "enabledByPolicy"
//   enable   -> state after RequestEnableAsync
//   disable  -> state after Disable
void RegisterStartupTaskChannel(flutter::BinaryMessenger* messenger);

#endif  // RUNNER_STARTUP_TASK_H_
