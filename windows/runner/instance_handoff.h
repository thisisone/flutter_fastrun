#ifndef RUNNER_INSTANCE_HANDOFF_H_
#define RUNNER_INSTANCE_HANDOFF_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

// Single instance, newest wins.
//
// When FastRun starts while another FastRun is running, the new process asks
// the old one to quit (so it saves its state and releases the global hotkey),
// waits for it to exit, then continues starting up.

// Window message the old instance receives when a new one starts.
UINT QuitRequestMessage();

// Takes the single-instance mutex, replacing a running instance if needed.
// Returns the mutex handle (close it on exit), or nullptr when the old
// instance could not be replaced (then the caller should exit).
// |replaced| is set to true when another instance was running.
HANDLE AcquireSingleInstance(bool* replaced);

// Registers the "fastrun/instance" channel. Dart receives "quitRequested"
// and is expected to save and exit the process.
void RegisterInstanceChannel(flutter::BinaryMessenger* messenger);

// Called from the window procedure for QuitRequestMessage().
void NotifyQuitRequested();

#endif  // RUNNER_INSTANCE_HANDOFF_H_
