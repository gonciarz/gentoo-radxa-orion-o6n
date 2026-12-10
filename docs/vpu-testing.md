# How to test a video processor

This is the method behind [vpu-results.md](vpu-results.md). It was developed for the VPU of the CIX P1, but most of it fits any video unit that Linux offers as a V4L2 memory-to-memory device (see [Other hardware](#other-hardware)).

One question is behind every test:

> Does the video processor give the same picture as a correct software decoder, and does that picture reach the screen?

A video that plays proves little. The player may have switched to software decoding, lost pictures, or shown slightly wrong ones. So each part is tested by itself.

## The steps

Work from the bottom up. If a step fails, the steps above it can't be trusted.

| Step | Question | Method | Good result | Script in `tests/` |
|---|---|---|---|---|
| 1 | Does the driver describe its formats correctly? | Ask for every picture format and compare the number of buffers with the V4L2 definition | all standard formats right | `vpu-format-check` |
| 2 | Is decoding **exact**? (H.264, HEVC, VP9, VP8, AV1) | Decode a file on the VPU and on the CPU, and compare a checksum of every picture | every picture identical | `vpu-test-ffmpeg.sh`, `vpu-test-gst.sh` |
| 3 | Is decoding **right**? (MPEG-2, MPEG-4, H.263, JPEG) | PSNR between the VPU's and the CPU's picture | above about 55 dB | `vpu-test-ffmpeg.sh`, `vpu-test-gst.sh` |
| 4 | How good is the **encoder**? | Encode a known picture on the VPU, decode it on the **CPU**, PSNR against the source, and the file size | close to a CPU encoder at the same size | `vpu-test-ffmpeg.sh`, `vpu-test-gst.sh`, `vpu-test-encode-sizes.sh` |
| 5 | Does it work at **every size**? | Repeat step 2 from 256x144 to 8K, with odd widths, in 8 and 10 bits | the same as at 1080p | `vpu-test-sizes.sh` |
| 6 | Does a player pass on the **right pictures**? | Compare the pictures VLC puts out with the source | all there, exact, in order | `vpu-test-vlc.sh` |
| 7 | Does the app **really use the VPU**? | Read the decoder's name in the app's own log | a V4L2 decoder, no software start | `vpu-test-apps.sh`, `vpu-test-apps-big.sh` |
| 8 | Are pictures **lost**? | Use the app's own counters while it plays in real time | all shown, few or none lost | `vpu-test-apps.sh`, `vpu-test-apps-big.sh` |
| 9 | Does it **look right**? | A person looks at the screen | normal colours and motion | — |

**Why "exact" in step 2:** these standards define the decoded picture down to the last bit. A picture that is "almost the same" is a fault. MPEG-2, MPEG-4, H.263 and JPEG allow small rounding differences, so step 3 measures them instead.

**PSNR** says in dB how close two pictures are. Identical pictures have no limit (`inf`). Above 40 dB, differences are hard to see; about 30 dB is visible; below 25 dB, something is usually broken or wrongly compared.

## Do it

Once, as root: the CPU encoders that make the test files, and the tools. GStreamer comes from [vpu-setup.md](vpu-setup.md#4-patch-the-programs); the player tests also need `mutter`, which is part of GNOME.

```bash
echo 'media-video/ffmpeg vpx x265 svt-av1 dav1d' > /etc/portage/package.use/ffmpeg-tests
emerge --ask --oneshot --newuse media-video/ffmpeg
emerge --ask media-tv/v4l-utils app-portage/portage-utils
```

Then as a normal user who may open `/dev/video*` (group `video`). Keep the computer idle meanwhile: no builds, no other video, no second test.

```bash
cd "$(portageq get_repo_path / o6n)"
python3 tests/tools/vpu-format-check.py           # does the driver describe its formats correctly?
bash tests/vpu-test-clips.sh             # once: makes the 1080p test files in ~/vpu-test

tests/vpu-test run before                # ffmpeg, GStreamer, VLC, sizes
# change one thing: a patch, a driver, a new version
tests/vpu-test run after
tests/vpu-test diff before after         # what changed
```

`run` takes the names of single tests, for example `tests/vpu-test run after ffmpeg sizes`:

| Name | Tests | Writes outside the results |
|---|---|---|
| `ffmpeg`, `gst` | all decoders and encoders at 1080p | nothing |
| `vlc` | the pictures VLC puts out | nothing |
| `sizes`, `encode` | decoding at 8 sizes up to 1080p, encoding from 720p to 8K | nothing |
| `apps` | Showtime and Firefox, 1080p and web sizes | `/tmp/o6n-fftest` |
| `big` | Showtime, VLC, Firefox and, if installed, Chromium at 1440p, 4K and 8K | `/tmp/o6n-fftest` |

`diff` leaves out times and speeds, because they vary a little in every run.

`run` also saves `versions.txt`: the kernel, the packages, the patches and the loaded driver. It comes from `tests/vpu-test-versions.sh`, which also runs on its own and changes nothing.

**4K, 8K and 10-bit decoding:**

```bash
SIZES="3840x2160 7680x4320" FRAMES=30 GST=0 bash tests/vpu-test-sizes.sh
SIZES=3840x2160 CODECS="h264-10 hevc-10 vp9-10 av1-10" FRAMES=30 GST=0 bash tests/vpu-test-sizes.sh
```

**Two videos of your own:**

```bash
# the same file, decoded by the CPU and by the VPU
python3 tests/tools/video-compare.py film.mkv film.mkv --ref-dec hevc --test-dec hevc_v4l2m2m --frames 300
```

It prints the number of pictures, how many are identical, PSNR, SSIM and the worst picture. It needs only ffmpeg and Python.

### Tools for single problems

They are in `tests/tools/`, apart from the film test, which uses the app test of the suite.

**A real film in the players:** lost pictures and CPU use in 4K and 2560x1440 at 60 pictures per second. The first command downloads 670 MB.

```bash
bash tests/vpu-test-film-prep.sh
PRESET="film-h264-k.mp4 film-hevc.mp4 film-hevc10.mp4 film-vp9.webm film-av1.webm film-h264-1440.mp4 film-hevc-1440.mp4 film-hevc10-1440.mp4 film-vp9-1440.webm film-av1-1440.webm" FPS=60 SECS=30 GSK=default bash tests/vpu-test-apps-big.sh
```

With clips of 15 s or more every player reports its CPU from 5 s after the film starts to the end of the clip, in percent of one core: all its processes, and the compositor apart. The same command with `CRHW=0 FFHW=0 VLCHW=0 GSTHW=0` gives the software numbers.

How the CPU is measured:

- **`perf stat`** counts the CPU time of the player's processes, of the compositor and of the whole board, apart for the big cores (Cortex-A720) and the small ones (Cortex-A520), with cycles, instructions and the clock speed. It needs `perf` (`dev-util/perf`) and `kernel.perf_event_paranoid` at 0: for one session `sudo sysctl kernel.perf_event_paranoid=0`, for good a line `kernel.perf_event_paranoid = 0` in a file in `/etc/sysctl.d/`; without them the test reports the CPU time from `/proc` only. The counters run with `--no-scale`: a counter for one core type only counts while the process is on that type, so scaling it up would invent work.
- **No pinning to cores.** During playback the board stays at 1.1–1.5 GHz on the big cores and the small ones stay idle, so the scheduler doesn't change the result.
- **Firefox runs with a copy of a used profile**, and the film starts 5 s after the page (`FFWAIT`). A new profile does first-start work that stalls the screen for up to 170 ms, about 11, 20 and 30 s after the start: the first pass of Firefox's update timers (Remote Settings, add-on updates) and the jobs it runs once nobody has touched the keyboard or mouse for 20 s. On Wayland Firefox takes its vsync on the main thread of its main process, so every such stall costs pictures. The test makes the used profile once with a 90 s start, in `/tmp/o6n-fftest/home/ff-template`, and again after 20 h (the daily jobs would be due again) or after a Firefox update. `FFNEW=1` uses a new profile for every film; then set `FFWAIT=60`.
- **Three rounds** with the VPU and three in software, alternating, on an idle board; the results are the median. The rounds differ by 1–3 points. A full round of 4 players and 10 films takes about 37 minutes.

**Five videos at once in Firefox:** does it crash? The last lines say how often, with a backtrace if there is a core dump.

```bash
RUNS=5 FILES="all/h264-nob.mp4 all/vp8.webm all/vp9.webm all/av1.webm all/vp9.webm" bash tests/tools/vpu-ff-crash-test.sh
```

**Delay at the start:** after how many packets does the first picture come out, when ffmpeg is used the way Firefox does?

```bash
gcc -O2 -o /tmp/v4l2dec-test tests/tools/v4l2dec-test.c $(pkg-config --cflags --libs libavformat libavcodec libavutil)
/tmp/v4l2dec-test ~/vpu-test/all/vp9.webm drm
```

**Line length (stride):** does the decoder keep a `bytesperline` the application asks for, also after the resolution change, and does the VPU really write the picture with it? The tool talks to the driver directly and compares the first frame with ffmpeg's software decoder. `0` asks for nothing, so it shows the driver's own choice.

```bash
gcc -O2 -o /tmp/v4l2-stride-test tests/tools/v4l2-stride-test.c $(pkg-config --cflags --libs libavformat libavcodec libavutil)
ffmpeg -f lavfi -i testsrc2=s=854x480:r=30 -frames:v 30 -c:v libx265 -preset ultrafast -x265-params log-level=none:bframes=0 -pix_fmt yuv420p /tmp/hevc-854x480.hevc
/tmp/v4l2-stride-test /tmp/hevc-854x480.hevc 0
/tmp/v4l2-stride-test /tmp/hevc-854x480.hevc 1024
```

## Players without a screen

`mutter --headless --virtual-monitor 2560x1440@60` is a GNOME desktop without a monitor that uses the real GPU. The scripts start it with its own home folder, D-Bus and browser profiles, so your own desktop isn't touched, and the tests also run over SSH.

| Player | Which decoder? | Pictures shown and lost |
|---|---|---|
| Showtime | GStreamer's log names the element, such as `v4l2h265dec` | counter in GStreamer's video sink |
| VLC | `-vv` names the module and the ffmpeg decoder | VLC's own `stats` command |
| Firefox | `MOZ_LOG=FFmpegVideo:5` names the codec and says hardware or software | `getVideoPlaybackQuality()` in a small test page |
| Chromium | its DevTools interface names the decoder: `V4L2VideoDecoder` is the VPU | the same test page |

**Software control:** `GSTHW=0` (Showtime), `VLCHW=0` (VLC), `FFHW=0` (Firefox) and `CRHW=0` (Chromium) switch off hardware decoding in `vpu-test-apps-big.sh`.

**Chromium's colours:** the script saves the last picture of every clip. Run it once with `CRHW=0` and once without, and it compares the two. That is how the wrong BT.709 colours were found. Use tagged clips for this, see the next section. Chromium has no software HEVC decoder, so for HEVC use the lossless clips `hevc-ll` and `vp9-ll`: they hold the same pixels, and the script compares HEVC on the VPU with VP9 in software.

**What this doesn't show:** the counters say that a picture was shown, not that it was right. That needs step 9.

## Colours: which matrix a player uses

A decoder returns YUV. To show it, the player converts it to RGB with a matrix: **BT.709** for HD video, **BT.601** for SD. A wrong matrix shifts strong colours (a green of 0, 216, 0 becomes 0, 255, 1) and costs about 37 dB in the comparison: 25 dB instead of 62.

The file says which matrix to use in its **colour tags** (container, or the codec's own header). Without tags, ITU-T H.273 leaves it to the player ("unspecified"), and players guess:

```mermaid
flowchart TD
    P["decoded picture (YUV)"] --> Q{"colour tag in the file?"}
    Q -- yes --> T["the tagged matrix"]
    T --> H{"Chromium, hardware path,<br/>limited-range BT.709?"}
    H -- "with the v4l2-bt709 patch,<br/>and everywhere else" --> OK1["BT.709 ✔"]
    H -- "without the patch<br/>(ChromeOS workaround)" --> BAD1["BT.601 ✘"]
    Q -- no --> G{"who decodes?"}
    G -- "Firefox, GStreamer, mpv,<br/>Chromium software: H.264, HEVC, VP8" --> S{"picture height"}
    S -- "HD" --> A709["BT.709"]
    S -- "SD" --> A601["BT.601"]
    G -- "Chromium software: VP9, AV1" --> B601["BT.601 at every size"]
    G -- "Chromium hardware path<br/>(V4L2, VA-API)" --> B709["BT.709 at every size"]
    classDef good fill:#d8f0d8,stroke:#2a7a2a
    classDef bad fill:#f6d6d6,stroke:#a33
    class OK1,A709,A601 good
    class BAD1,B601,B709 bad
```

Firefox, GStreamer and mpv guess by height (BT.709 from about 720 lines, BT.601 below); so does Chromium in software for H.264, HEVC and VP8.

The red boxes are where Chromium disagrees with itself: an untagged VP9 or AV1 file looks different with and without the VPU. That is Chromium, not the VPU.

**So the test clips carry tags,** as real encoders write them: `vpu-test-apps-big.sh` converts the test picture with the BT.709 matrix and tags it BT.709 above 576 lines, BT.601 below. With tags, every player must show the same picture with and without the VPU. `TAG=0` makes untagged clips, to see a player's guess.

**What the numbers mean:** the last picture on the screen, VPU against software. 60 dB and more: the same picture. 45–55 dB: the same matrix, most likely scaled a little differently (a 480p clip is enlarged to the 1280-pixel-wide video element, and the GPU and the CPU interpolate the sharp edges of the test picture differently; not proven). About 25 dB: a wrong matrix. The canvas copy (`drawImage`) is always 30–35 dB because Chromium reads it back in its own way, so only the screen picture counts.

## The test files

The main picture is ffmpeg's `testsrc2`: moving shapes, gradients, sharp edges and a counter, without copyright. It finds wrong pictures well, but it's easy to compress, so it **flatters speed and quality**.

For those, use a real film. `tests/vpu-test-film-prep.sh` makes a 30-second scene of Big Buck Bunny (© Blender Foundation, CC BY 3.0) in five formats, in 4K and 2560x1440 ([how](#tools-for-single-problems)).

These files are worth having because each one found a fault:

| File | Fault it found |
|---|---|
| width 426, 480, 608 or 854 | line length the GPU couldn't import; Firefox went back to software |
| MP4 with H.264 and no B-frames | pictures without a display time; VLC showed nothing |
| WebM without colour tags | GStreamer refused the stream |
| clips without colour tags | hid that Chromium converted BT.709 as BT.601, and later made a fix look like a new fault ([colours](#colours-which-matrix-a-player-uses)) |
| VP8 in 4K | size limit set too low in the driver |
| 10-bit in 8K | too many buffers for the VPU's memory window; the firmware failed |
| 12-bit, 4:2:2 and 4:4:4 | not supported by the hardware; ffmpeg hung instead of refusing them |

The last row matters as much as the others: **a decoder must refuse what it can't do,** so the player can switch to software.

## Mistakes we made

| Mistake | What it looked like | What to do |
|---|---|---|
| The two videos had different **colour tags**, and ffmpeg converted the colours without saying so | a perfect VP9 file at 23.6 dB instead of 42.4 | reset the tags on both sides |
| Full and limited **colour range** mixed up (JPEG) | 28 dB instead of 75 | compare JPEG as full range |
| The checking program was slow and **held up the player** | torn and repeated pictures | read everything into memory first |
| VLC's raw output has a small **header before each picture** | every picture "wrong" | read the headers |
| VLC had **no window** | "0 late pictures", a perfect result for a player that showed nothing | count the pictures shown, and report a missing output |
| A harmless message was taken for an **error** | "Firefox shows no AV1" | look the message up in the source code |
| Only **one kind of file** was tested | H.264 looked fine in VLC until an MP4 without B-frames came | use the list above |
| The CPU window **started too late** | a player at half its real CPU, and Firefox not measured at all | check that the window covers the whole film (start, end) |
| `perf` **scaled** the counters of one core type | work on the small cores that never ran | `perf stat --no-scale` |
| Firefox started the film **right after its own start** | 37–70 lost pictures and 66–76% CPU with the VPU, from the new profile | use a copy of a used profile (or start the film 60 s later) |
| **Two jobs ran at once** | lost pictures in every player | the large player test and the film script share a lock; repeat the test on an idle computer |
| The encoder ignored the **bitrate** | quality too good to be true | print the file size next to the dB value |

## Reporting a fault

One fault per report. This template keeps it complete:

```
Environment:  board, chip, kernel, driver version, program version, distribution patches
Problem:      one sentence: what happens, and what should happen
Reproduce:    the ffmpeg command that makes the file, then the exact command that fails
Result:       the numbers, for example "4 of 90 pictures decoded"
Control:      the same with the software decoder or another program: "90 of 90"
Cause:        file and function, and why (say so if it is a guess)
Fix:          the patch, and what it changes
Tested:       before and after with the same files; other codecs and sizes that still work
Not tested:   ...
```

An example of "Tested", for the `enc-data-offset` patch for ffmpeg:

| | Before | After |
|---|---|---|
| VP9 from the VPU, decoded by `libvpx` | 1–4 of 90 pictures | 90 of 90 |
| The same, decoded by ffmpeg's `vp9` (control) | 90 of 90, 42.38 dB | 90 of 90, 42.38 dB |
| HEVC, size and quality | 2520 KiB, 43.03 dB | 2251 KiB, 43.03 dB |

## Other hardware

The method works for any video unit. The scripts expect a **stateful** V4L2 decoder, which takes whole video streams: ffmpeg's `*_v4l2m2m` decoders and GStreamer's `v4l2h264dec`, `v4l2h265dec` and so on. They have only been run on the CIX P1.

- **Device numbers:** `vpu-format-check.py` takes the decoder and the encoder device as arguments. `vpu-test-sizes.sh` reads the line length from `/dev/video0`.
- **Missing codecs:** the scripts test what the CIX P1 can do. Other hardware will show failures for codecs it doesn't have. `CODECS` limits the sizes and the large player test.
- **Stateless decoders,** as on many Rockchip and Allwinner chips, use other decoder names in ffmpeg and GStreamer, so the commands in the scripts have to be changed.

## Not covered yet

- Films with grain and fast motion: the film scene so far is animation.
- The picture on the real screen, other than by looking at it.
- Hours of playback, and many videos at once.
- Power use.
