#include "startup_task.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <objbase.h>
#include <windows.h>
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.h>

#include <memory>
#include <string>

namespace {

using winrt::Windows::ApplicationModel::StartupTask;
using winrt::Windows::ApplicationModel::StartupTaskState;
using winrt::Windows::Foundation::AsyncStatus;
using winrt::Windows::Foundation::IAsyncOperation;

// Must match msix_config.startup_task.task_id in pubspec.yaml.
constexpr wchar_t kTaskId[] = L"FastRunStartup";

// The Flutter platform thread is an STA, where IAsyncOperation::get() must
// not block. Wait with CoWaitForMultipleHandles, which keeps COM pumping.
template <typename T>
T Await(IAsyncOperation<T> const& op) {
  HANDLE done = CreateEventW(nullptr, TRUE, FALSE, nullptr);
  op.Completed([done](auto const&, AsyncStatus) { SetEvent(done); });
  DWORD index = 0;
  CoWaitForMultipleHandles(COWAIT_DEFAULT, INFINITE, 1, &done, &index);
  CloseHandle(done);
  return op.GetResults();
}

std::string StateName(StartupTaskState state) {
  switch (state) {
    case StartupTaskState::Enabled:
      return "enabled";
    case StartupTaskState::DisabledByUser:
      return "disabledByUser";
    case StartupTaskState::DisabledByPolicy:
      return "disabledByPolicy";
    case StartupTaskState::EnabledByPolicy:
      return "enabledByPolicy";
    default:
      return "disabled";
  }
}

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;

}  // namespace

void RegisterStartupTaskChannel(flutter::BinaryMessenger* messenger) {
  g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "fastrun/startup",
      &flutter::StandardMethodCodec::GetInstance());

  g_channel->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const std::string& method = call.method_name();
        if (method != "getState" && method != "enable" && method != "disable") {
          result->NotImplemented();
          return;
        }
        try {
          StartupTask task = Await(StartupTask::GetAsync(kTaskId));
          StartupTaskState state = task.State();
          if (method == "enable") {
            state = Await(task.RequestEnableAsync());
          } else if (method == "disable") {
            task.Disable();
            state = task.State();
          }
          result->Success(flutter::EncodableValue(StateName(state)));
        } catch (winrt::hresult_error const& e) {
          result->Error("startup_task", winrt::to_string(e.message()));
        } catch (...) {
          result->Error("startup_task", "unknown error");
        }
      });
}
