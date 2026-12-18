// Copyright 2026 The gentoo-radxa-orion-o6n authors
// SPDX-License-Identifier: BSD-3-Clause
//
// v4l2-sandbox-probe: which /dev/videoN and /dev/mediaN nodes the proposed
// Chromium GPU sandbox change (patches/www-client/ungoogled-chromium/
// ungoogled-chromium-158-v4l2-linux-sandbox.patch) would let the GPU process
// open on this machine, and which stay blocked. IsV4L2MemToMemDevice() and
// MediaDeviceMatches() are copied unchanged from the patch; the loop is the
// same as AddLinuxV4L2M2MPermissions(), but prints every node.
// Opens each node once with O_NONBLOCK and asks VIDIOC_QUERYCAP or
// MEDIA_IOC_DEVICE_INFO, nothing else. Run as the user that runs the browser.
//
//   g++ -O2 -o v4l2-sandbox-probe v4l2-sandbox-probe.cc && ./v4l2-sandbox-probe
//
// Test with the kernel's virtual drivers (CONFIG_V4L_TEST_DRIVERS):
//   sudo modprobe vivid; sudo modprobe vim2m; sudo modprobe visl
// expected: vim2m and visl allowed with their media nodes, vivid's video nodes
// (a fake webcam) and its media node blocked.

#include <fcntl.h>
#include <linux/media.h>
#include <linux/videodev2.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <cstdint>
#include <cstdio>
#include <vector>

// Stand-ins for Chromium's macros, so the copied functions build unchanged.
#define UNSAFE_TODO(x) (x)

// True for a memory-to-memory node (decoder, encoder, image processor), false
// for webcams and other capture-only devices.
bool IsV4L2MemToMemDevice(const struct v4l2_capability& caps) {
  const uint32_t device_caps = (caps.capabilities & V4L2_CAP_DEVICE_CAPS)
                                   ? caps.device_caps
                                   : caps.capabilities;
  if (device_caps & (V4L2_CAP_VIDEO_M2M | V4L2_CAP_VIDEO_M2M_MPLANE)) {
    return true;
  }
  // Some older drivers announce both queues instead of the M2M capability.
  return ((device_caps & V4L2_CAP_VIDEO_CAPTURE_MPLANE) &&
          (device_caps & V4L2_CAP_VIDEO_OUTPUT_MPLANE)) ||
         ((device_caps & V4L2_CAP_VIDEO_CAPTURE) &&
          (device_caps & V4L2_CAP_VIDEO_OUTPUT));
}

// The same match as V4L2Device::GetRequestsQueue(): by bus_info when both
// sides fill it in, then by driver name.
bool MediaDeviceMatches(const struct media_device_info& media_info,
                        const struct v4l2_capability& caps) {
  const char* video_bus = reinterpret_cast<const char*>(caps.bus_info);
  const char* media_bus = reinterpret_cast<const char*>(media_info.bus_info);
  if (UNSAFE_TODO(strnlen(video_bus, sizeof(caps.bus_info))) > 0 &&
      UNSAFE_TODO(strnlen(media_bus, sizeof(media_info.bus_info))) > 0 &&
      UNSAFE_TODO(strncmp(video_bus, media_bus, sizeof(caps.bus_info)))) {
    return false;
  }
  return !UNSAFE_TODO(strncmp(reinterpret_cast<const char*>(caps.driver),
                              reinterpret_cast<const char*>(media_info.driver),
                              sizeof(caps.driver)));
}

int main() {
  struct M2M {
    int index;
    struct v4l2_capability caps;
  };
  std::vector<M2M> m2m_devices;
  int allowed = 0;
  // The same ranges as V4L2Device: /dev/video0..255 and /dev/media0..9.
  for (int i = 0; i < 256; ++i) {
    char path[32];
    snprintf(path, sizeof(path), "/dev/video%d", i);
    int fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
      continue;
    }
    struct v4l2_capability caps = {};
    const bool ok = ioctl(fd, VIDIOC_QUERYCAP, &caps) == 0;
    close(fd);
    if (!ok) {
      printf("blocked %-13s (VIDIOC_QUERYCAP failed)\n", path);
      continue;
    }
    const uint32_t device_caps = (caps.capabilities & V4L2_CAP_DEVICE_CAPS)
                                     ? caps.device_caps
                                     : caps.capabilities;
    const bool m2m = IsV4L2MemToMemDevice(caps);
    printf("%s %-13s driver %-12.16s bus %-24.32s caps 0x%08x\n",
           m2m ? "allow  " : "blocked", path, (const char*)caps.driver,
           (const char*)caps.bus_info, device_caps);
    if (m2m) {
      m2m_devices.push_back({i, caps});
      ++allowed;
    }
  }
  for (int i = 0; i < 10; ++i) {
    char path[32];
    snprintf(path, sizeof(path), "/dev/media%d", i);
    int fd = open(path, O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) {
      continue;
    }
    struct media_device_info info = {};
    const bool ok = ioctl(fd, MEDIA_IOC_DEVICE_INFO, &info) == 0;
    close(fd);
    if (!ok) {
      printf("blocked %-13s (MEDIA_IOC_DEVICE_INFO failed)\n", path);
      continue;
    }
    int match = -1;
    for (const auto& d : m2m_devices) {
      if (MediaDeviceMatches(info, d.caps)) {
        match = d.index;
        break;
      }
    }
    printf("%s %-13s driver %-12.16s bus %-24.32s", match >= 0 ? "allow  " : "blocked",
           path, info.driver, info.bus_info);
    if (match >= 0) {
      printf(" matches /dev/video%d", match);
      ++allowed;
    }
    printf("\n");
  }
  printf("%d nodes allowed\n", allowed);
  return 0;
}
