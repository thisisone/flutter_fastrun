#ifndef RUNNER_FOLDER_PICKER_H_
#define RUNNER_FOLDER_PICKER_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Registers the "fastrun/dialog" method channel.
//
// Methods:
//   pickFolder(String? initialDir) -> String? : shows the Windows folder
//     picker owned by the app window; null if cancelled.
void RegisterFolderPickerChannel(flutter::BinaryMessenger* messenger,
                                 HWND hwnd);

#endif  // RUNNER_FOLDER_PICKER_H_
