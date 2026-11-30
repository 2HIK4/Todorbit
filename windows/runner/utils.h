#ifndef RUNNER_UTILS_H_
#define RUNNER_UTILS_H_

#include <cstddef>
#include <string>
#include <vector>

// Creates a console for the process, and redirects stdout and stderr to
// it for both the runner and the Flutter library.
void CreateAndAttachConsole();

// Takes a null-terminated wchar_t* encoded in UTF-16 and returns a std::string
// encoded in UTF-8. Returns an empty std::string on failure.
std::string Utf8FromUtf16(const wchar_t* utf16_string);

// Gets the command line arguments passed in as a std::vector<std::string>,
// encoded in UTF-8. Returns an empty std::vector<std::string> on failure.
std::vector<std::string> GetCommandLineArguments();

inline constexpr unsigned long kSmartImportActivation = 0x5444494D;
inline constexpr std::size_t kSmartImportPathBytes = 4 * 32767;
bool IsTodorbitPath(const std::string& path);

#endif  // RUNNER_UTILS_H_
