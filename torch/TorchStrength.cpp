// SPDX-License-Identifier: Apache-2.0
// Interposer for the Build-ID guarded Emerald HyperOS 3 camera AIDL ABI.
#include <aidl/android/hardware/camera/device/CameraMetadata.h>
#include <algorithm>
#include <android/binder_auto_utils.h>
#include <android/log.h>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <dlfcn.h>
#include <elf.h>
#include <fcntl.h>
#include <link.h>
#include <mutex>
#include <system/camera_metadata.h>
#include <unistd.h>
#include <vector>
using Status = ndk::ScopedAStatus;
using Metadata = aidl::android::hardware::camera::device::CameraMetadata;
static_assert(sizeof(Metadata) == 24);
static constexpr char node[] =
    "/sys/module/emerald_torch/parameters/current_ua";
static constexpr int currents[] = {50000,  62500,  75000,  87500,
                                   100000, 112500, 125000, 150000,
                                   175000, 200000, 237500, 275000};
static constexpr int levelCount = sizeof(currents) / sizeof(currents[0]);
static constexpr int defaultLevel =
    5; // Preserve the previous nominal 100 mA output.
static std::mutex lock;
#define LOG(...)                                                               \
  __android_log_print(ANDROID_LOG_DEBUG, "EmeraldTorch", __VA_ARGS__)
#define MODE "_ZN4mcam4aidl16AidlCameraDevice12setTorchModeEb"
#define CHARS                                                                  \
  "_ZN4mcam4aidl16AidlCameraDevice24getCameraCharacteristicsEPN4aidl7android8" \
  "hardware6camera6device14CameraMetadataE"
#define GET "_ZN4mcam4aidl16AidlCameraDevice21getTorchStrengthLevelEPi"
#define TURN "_ZN4mcam4aidl16AidlCameraDevice28turnOnTorchWithStrengthLevelEi"
#define CALLBACK                                                               \
  "_ZN4mcam4aidl26AidlCameraProviderCallback23onTorchModeStatusChangeEPKcj"
template <class T> static T original(const char *s) {
  return reinterpret_cast<T>(dlsym(RTLD_NEXT, s));
}
// This vendor constructor stores CreationInfo's instance ID at +0x78.
// Never read that field unless its GNU Build ID matches the audited library.
static bool vendorAbiMatches() {
  static const bool match = [] {
    auto symbol = dlsym(RTLD_NEXT, CHARS);
    Dl_info info{};
    if (!symbol || !dladdr(symbol, &info) || !info.dli_fbase)
      return false;
    struct Check {
      const void *base;
      bool match;
    };
    Check check{info.dli_fbase, false};
    dl_iterate_phdr(
        [](dl_phdr_info *image, size_t, void *arg) {
          auto *check = static_cast<Check *>(arg);
          if (reinterpret_cast<const void *>(image->dlpi_addr) != check->base)
            return 0;
          constexpr uint8_t expected[] = {0x64, 0xb2, 0x8a, 0x14, 0xdc, 0x57,
                                          0xb4, 0x0e, 0xf0, 0xdc, 0x07, 0x8c,
                                          0xdc, 0xb0, 0xa5, 0xff};
          for (size_t i = 0; i < image->dlpi_phnum; i++) {
            const auto &ph = image->dlpi_phdr[i];
            if (ph.p_type != PT_NOTE)
              continue;
            auto *cursor = reinterpret_cast<const uint8_t *>(image->dlpi_addr +
                                                             ph.p_vaddr);
            size_t left = ph.p_memsz;
            while (left >= sizeof(Elf64_Nhdr)) {
              Elf64_Nhdr note{};
              memcpy(&note, cursor, sizeof(note));
              cursor += sizeof(note);
              left -= sizeof(note);
              size_t names =
                  (static_cast<size_t>(note.n_namesz) + 3) & ~size_t(3);
              size_t desc =
                  (static_cast<size_t>(note.n_descsz) + 3) & ~size_t(3);
              if (names > left || desc > left - names)
                break;
              if (note.n_type == NT_GNU_BUILD_ID && note.n_namesz == 4 &&
                  note.n_descsz == sizeof(expected) &&
                  !memcmp(cursor, "GNU", 4) &&
                  !memcmp(cursor + names, expected, sizeof(expected)))
                check->match = true;
              cursor += names + desc;
              left -= names + desc;
            }
          }
          return 1;
        },
        &check);
    LOG("vendor ABI guard: %s", check.match ? "matched" : "disabled");
    return check.match;
  }();
  return match;
}
static int instanceId(void *self) {
  int id = -1;
  memcpy(&id, static_cast<char *>(self) + 0x78, 4);
  return id;
}
// Saved vendor metadata: logical camera 4 contains physical cameras 0 and 2.
// Both 0 and 4 address the same rear flash; SystemUI prefers the logical route.
static bool supportsStrength(void *self) {
  if (!vendorAbiMatches() || access(node, R_OK | W_OK) != 0)
    return false;
  int id = instanceId(self);
  return id == 0 || id == 4;
}
static int readCurrent() {
  char b[16] = {};
  int fd = open(node, O_RDONLY | O_CLOEXEC);
  if (fd < 0)
    return -1;
  ssize_t n = read(fd, b, sizeof(b) - 1);
  close(fd);
  if (n <= 0)
    return -1;
  int value = -1;
  return sscanf(b, "%d", &value) == 1 ? value : -1;
}
static bool writeCurrent(int ua) {
  char b[16];
  int n = snprintf(b, sizeof(b), "%d\n", ua);
  int fd = open(node, O_WRONLY | O_CLOEXEC);
  if (fd < 0) {
    LOG("open current: %s", strerror(errno));
    return false;
  }
  ssize_t r;
  do {
    r = write(fd, b, n);
  } while (r < 0 && errno == EINTR);
  int err = errno;
  close(fd);
  if (r != n)
    LOG("write %d: %s", ua, strerror(err));
  return r == n;
}
static Status error(int code) { return Status::fromServiceSpecificError(code); }
using ModeFn = Status (*)(void *, bool);
using CharsFn = Status (*)(void *, Metadata *);
using GetFn = Status (*)(void *, int *);
using TurnFn = Status (*)(void *, int);
static bool setTag(camera_metadata_t *m, uint32_t tag, int value) {
  camera_metadata_entry_t e;
  return find_camera_metadata_entry(m, tag, &e) == 0
             ? update_camera_metadata_entry(m, e.index, &value, 1, nullptr) == 0
             : add_camera_metadata_entry(m, tag, &value, 1) == 0;
}
static bool patchMetadata(Metadata *out) {
  if (!out || out->metadata.empty())
    return false;
  auto *old = reinterpret_cast<camera_metadata_t *>(out->metadata.data());
  camera_metadata_ro_entry_t e;
  if (find_camera_metadata_ro_entry(old, ANDROID_FLASH_INFO_AVAILABLE, &e) ||
      !e.count || !e.data.u8[0])
    return false;
  auto *m =
      allocate_camera_metadata(get_camera_metadata_entry_count(old) + 4,
                               get_camera_metadata_data_count(old) + 1024);
  if (!m)
    return false;
  bool ok = append_camera_metadata(m, old) == 0;
  std::vector<int32_t> keys;
  if (ok && !find_camera_metadata_ro_entry(
                m, ANDROID_REQUEST_AVAILABLE_CHARACTERISTICS_KEYS, &e))
    keys.assign(e.data.i32, e.data.i32 + e.count);
  for (int32_t tag : {ANDROID_FLASH_INFO_STRENGTH_MAXIMUM_LEVEL,
                      ANDROID_FLASH_INFO_STRENGTH_DEFAULT_LEVEL})
    if (std::find(keys.begin(), keys.end(), tag) == keys.end())
      keys.push_back(tag);
  ok = ok && setTag(m, ANDROID_FLASH_INFO_STRENGTH_MAXIMUM_LEVEL, levelCount) &&
       setTag(m, ANDROID_FLASH_INFO_STRENGTH_DEFAULT_LEVEL, defaultLevel);
  camera_metadata_entry_t ke;
  if (ok)
    ok = find_camera_metadata_entry(
             m, ANDROID_REQUEST_AVAILABLE_CHARACTERISTICS_KEYS, &ke) == 0 &&
         update_camera_metadata_entry(m, ke.index, keys.data(), keys.size(),
                                      nullptr) == 0;
  if (ok) {
    sort_camera_metadata(m);
    auto *b = reinterpret_cast<uint8_t *>(m);
    out->metadata.assign(b, b + get_camera_metadata_size(m));
  }
  free_camera_metadata(m);
  return ok;
}
__attribute__((visibility("default"))) Status
hookChars(void *, Metadata *) __asm__(CHARS);
Status hookChars(void *self, Metadata *out) {
  auto fn = original<CharsFn>(CHARS);
  if (!fn)
    return error(6);
  auto status = fn(self, out);
  if (status.isOk() && supportsStrength(self))
    LOG("metadata camera%d: patched=%d max=%d default=%d", instanceId(self),
        patchMetadata(out), levelCount, defaultLevel);
  return status;
}
__attribute__((visibility("default"))) Status hookMode(void *,
                                                       bool) __asm__(MODE);
Status hookMode(void *self, bool enabled) {
  auto fn = original<ModeFn>(MODE);
  if (!fn)
    return error(6);
  if (!supportsStrength(self))
    return fn(self, enabled);
  std::lock_guard<std::mutex> guard(lock);
  int before = readCurrent();
  auto status = fn(self, enabled);
  if (!status.isOk())
    return status;
  if (!writeCurrent(enabled ? (before > 0 ? before : currents[defaultLevel - 1])
                            : 0)) {
    fn(self, false);
    return error(6);
  }
  LOG("mode enabled=%d current_ua=%d", enabled, readCurrent());
  return status;
}
__attribute__((visibility("default"))) Status hookTurn(void *,
                                                       int) __asm__(TURN);
Status hookTurn(void *self, int level) {
  if (!supportsStrength(self)) {
    auto fn = original<TurnFn>(TURN);
    return fn ? fn(self, level) : error(6);
  }
  if (level < 1 || level > levelCount)
    return error(1);
  std::lock_guard<std::mutex> guard(lock);
  auto fn = original<ModeFn>(MODE);
  if (!fn)
    return error(6);
  auto status = fn(self, true);
  if (!status.isOk())
    return status;
  if (!writeCurrent(currents[level - 1])) {
    fn(self, false);
    return error(6);
  }
  LOG("strength=%d current_ua=%d", level, currents[level - 1]);
  return Status::ok();
}
__attribute__((visibility("default"))) Status hookGet(void *,
                                                      int *) __asm__(GET);
Status hookGet(void *self, int *level) {
  if (!supportsStrength(self)) {
    auto fn = original<GetFn>(GET);
    return fn ? fn(self, level) : error(6);
  }
  if (!level)
    return error(1);
  int ua = readCurrent();
  if (ua < 0)
    return error(6);
  *level = defaultLevel;
  for (int i = 0; i < levelCount; i++)
    if (currents[i] == ua)
      *level = i + 1;
  return Status::ok();
}
extern "C" __attribute__((visibility("default"))) void
hookCallback(void *, const char *, unsigned int) __asm__(CALLBACK);
void hookCallback(void *self, const char *id, unsigned int status) {
  LOG("torch callback id=%s status=%u", id ? id : "null", status);
  // The vendor forwards the standard 0=unavailable,1=off,2=on values unchanged.
  // Do not touch the camera device's state while its original callback is
  // running.
  if (vendorAbiMatches() && id && status != 2 && readCurrent() > 0) {
    const char *last = strrchr(id, '/');
    const char *camera = last ? last + 1 : id;
    if (!strcmp(camera, "0") || !strcmp(camera, "4"))
      writeCurrent(0);
  }
  auto fn = original<void (*)(void *, const char *, unsigned int)>(CALLBACK);
  if (fn)
    fn(self, id, status);
}
__attribute__((constructor)) static void init() {
  LOG("loaded torch shim (%d levels, max %d uA, rear camera 0 and logical "
      "camera 4)",
      levelCount, currents[levelCount - 1]);
}
