#include "instance_handoff.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <string>
#include <vector>

namespace {

using flutter::EncodableValue;

constexpr wchar_t kMutexName[] = L"Local\\FastRun_SingleInstance_Mutex";
constexpr wchar_t kWindowClass[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kWindowTitle[] = L"FastRun";

// Time the old instance gets to save and exit by itself.
constexpr DWORD kGracefulWaitMs = 4000;
// Time to wait after forcing it to close.
constexpr DWORD kForcedWaitMs = 3000;

std::unique_ptr<flutter::MethodChannel<EncodableValue>> g_channel;

// True if |pid| runs an executable named fastrun.exe.
bool IsFastRunProcess(DWORD pid) {
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) return false;
  wchar_t path[MAX_PATH * 2];
  DWORD size = static_cast<DWORD>(std::size(path));
  bool ok = ::QueryFullProcessImageNameW(process, 0, path, &size) != 0;
  ::CloseHandle(process);
  if (!ok) return false;
  std::wstring p(path, size);
  const size_t slash = p.find_last_of(L"\\/");
  std::wstring name = slash == std::wstring::npos ? p : p.substr(slash + 1);
  return ::CompareStringOrdinal(name.c_str(), -1, L"fastrun.exe", -1, TRUE) ==
         CSTR_EQUAL;
}

// Top-level FastRun windows that belong to other processes.
std::vector<HWND> FindOtherInstances() {
  struct Ctx {
    std::vector<HWND> found;
  } ctx;
  ::EnumWindows(
      [](HWND hwnd, LPARAM lparam) -> BOOL {
        auto* ctx = reinterpret_cast<Ctx*>(lparam);
        wchar_t cls[64];
        if (::GetClassNameW(hwnd, cls, 64) == 0 ||
            wcscmp(cls, kWindowClass) != 0) {
          return TRUE;
        }
        wchar_t title[64];
        ::GetWindowTextW(hwnd, title, 64);
        if (wcscmp(title, kWindowTitle) != 0) return TRUE;
        DWORD pid = 0;
        ::GetWindowThreadProcessId(hwnd, &pid);
        if (pid != ::GetCurrentProcessId() && IsFastRunProcess(pid)) {
          ctx->found.push_back(hwnd);
        }
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&ctx));
  return ctx.found;
}

bool Owned(DWORD wait) { return wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED; }

}  // namespace

UINT QuitRequestMessage() {
  static const UINT message = ::RegisterWindowMessageW(L"FastRun_QuitRequest");
  return message;
}

HANDLE AcquireSingleInstance(bool* replaced) {
  *replaced = false;
  HANDLE mutex = ::CreateMutexW(nullptr, TRUE, kMutexName);
  if (mutex == nullptr) return nullptr;
  if (::GetLastError() != ERROR_ALREADY_EXISTS) return mutex;
  *replaced = true;

  // 1) Ask politely: the old instance saves and exits.
  for (HWND hwnd : FindOtherInstances()) {
    ::PostMessageW(hwnd, QuitRequestMessage(), 0, 0);
  }
  if (Owned(::WaitForSingleObject(mutex, kGracefulWaitMs))) return mutex;

  // 2) It did not exit (older version without the handler, or hung): close it.
  for (HWND hwnd : FindOtherInstances()) {
    DWORD pid = 0;
    ::GetWindowThreadProcessId(hwnd, &pid);
    HANDLE process = ::OpenProcess(PROCESS_TERMINATE, FALSE, pid);
    if (process != nullptr) {
      ::TerminateProcess(process, 0);
      ::CloseHandle(process);
    }
  }
  if (Owned(::WaitForSingleObject(mutex, kForcedWaitMs))) return mutex;

  ::CloseHandle(mutex);
  return nullptr;
}

void RegisterInstanceChannel(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "fastrun/instance",
      &flutter::StandardMethodCodec::GetInstance());
}

void NotifyQuitRequested() {
  if (g_channel) g_channel->InvokeMethod("quitRequested", nullptr);
}
