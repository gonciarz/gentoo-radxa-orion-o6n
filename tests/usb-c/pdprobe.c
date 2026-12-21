// Copyright 2026 The gentoo-radxa-orion-o6n authors
// SPDX-License-Identifier: BSD-3-Clause
//
// pdprobe.efi: does the USB-C PD chip of the Radxa Orion O6N answer on I2C5
// inside the firmware? A UEFI application, started from GRUB's command line
// (chainloader). It only reads, apart from the register-select byte of the
// write-then-read that the firmware's PdDxe and Linux's rts5453h driver use:
//   1. lists the firmware's I2C buses (CIX I2C device paths),
//   2. asks CIX's PdDxe which port state it holds (read from the chip, or
//      its fallback default PcdTypecPortDefaultModes),
//   3. reads the 6-byte data status (register 0x5F) from 0x51 on I2C5,
//   4. scans I2C5 and I2C7 with 1-byte reads,
//   5. dumps the I2C5 and I2C7 controller registers (not the FIFO register).
// Prints to the screen and writes \EFI\o6n\pdprobe-N.txt on the ESP.
// GUIDs and structures from Radxa's edk2-platforms (cix_p1_dev_2026q2):
// Silicon/CIX/Sky1/CixPkg.dec, Include/Protocol/I2cDevicePath.h,
// PdProtocol.h, Library/PdLib.h; standard ones from edk2's MdePkg.
//
// Build with clang and lld-link, no gnu-efi: see build.sh and README.md.

typedef unsigned char UINT8;
typedef unsigned short UINT16;
typedef unsigned int UINT32;
typedef unsigned long long UINT64;
typedef UINT64 UINTN;
typedef UINTN EFI_STATUS;
typedef void *EFI_HANDLE;
typedef void *EFI_EVENT;
typedef UINT16 CHAR16;

#define EFI_ERROR(s) (((long long)(s)) < 0)
#define NULL ((void *)0)

typedef struct { UINT32 a; UINT16 b, c; UINT8 d[8]; } EFI_GUID;

typedef struct { UINT64 Signature; UINT32 Revision, HeaderSize, CRC32, Reserved; } EFI_TABLE_HEADER;

typedef struct SIMPLE_TEXT_OUT {
  void *Reset;
  EFI_STATUS (*OutputString)(struct SIMPLE_TEXT_OUT *, CHAR16 *);
} SIMPLE_TEXT_OUT;

typedef struct { UINT16 ScanCode; CHAR16 UnicodeChar; } EFI_INPUT_KEY;
typedef struct SIMPLE_TEXT_IN {
  EFI_STATUS (*Reset)(struct SIMPLE_TEXT_IN *, UINT8);
  EFI_STATUS (*ReadKeyStroke)(struct SIMPLE_TEXT_IN *, EFI_INPUT_KEY *);
  EFI_EVENT WaitForKey;
} SIMPLE_TEXT_IN;

typedef struct {
  EFI_TABLE_HEADER Hdr;
  void *RaiseTPL, *RestoreTPL;
  void *AllocatePages, *FreePages, *GetMemoryMap, *AllocatePool;
  EFI_STATUS (*FreePool)(void *);
  void *CreateEvent, *SetTimer;
  EFI_STATUS (*WaitForEvent)(UINTN, EFI_EVENT *, UINTN *);
  void *SignalEvent, *CloseEvent, *CheckEvent;
  void *InstallProtocolInterface, *ReinstallProtocolInterface, *UninstallProtocolInterface;
  EFI_STATUS (*HandleProtocol)(EFI_HANDLE, EFI_GUID *, void **);
  void *Reserved, *RegisterProtocolNotify, *LocateHandle, *LocateDevicePath, *InstallConfigurationTable;
  void *LoadImage, *StartImage, *Exit, *UnloadImage, *ExitBootServices;
  void *GetNextMonotonicCount;
  EFI_STATUS (*Stall)(UINTN);
  void *SetWatchdogTimer;
  void *ConnectController, *DisconnectController;
  void *OpenProtocol, *CloseProtocol, *OpenProtocolInformation;
  void *ProtocolsPerHandle;
  EFI_STATUS (*LocateHandleBuffer)(UINTN, EFI_GUID *, void *, UINTN *, EFI_HANDLE **);
  EFI_STATUS (*LocateProtocol)(EFI_GUID *, void *, void **);
} EFI_BOOT_SERVICES;

typedef struct {
  EFI_TABLE_HEADER Hdr;
  CHAR16 *FirmwareVendor;
  UINT32 FirmwareRevision;
  EFI_HANDLE ConsoleInHandle;
  SIMPLE_TEXT_IN *ConIn;
  EFI_HANDLE ConsoleOutHandle;
  SIMPLE_TEXT_OUT *ConOut;
  EFI_HANDLE StandardErrorHandle;
  SIMPLE_TEXT_OUT *StdErr;
  void *RuntimeServices;
  EFI_BOOT_SERVICES *BootServices;
} EFI_SYSTEM_TABLE;

typedef struct {
  UINT32 Revision;
  EFI_HANDLE ParentHandle;
  EFI_SYSTEM_TABLE *SystemTable;
  EFI_HANDLE DeviceHandle;
} EFI_LOADED_IMAGE;

typedef struct EFI_FILE {
  UINT64 Revision;
  EFI_STATUS (*Open)(struct EFI_FILE *, struct EFI_FILE **, CHAR16 *, UINT64, UINT64);
  EFI_STATUS (*Close)(struct EFI_FILE *);
  EFI_STATUS (*Delete)(struct EFI_FILE *);
  EFI_STATUS (*Read)(struct EFI_FILE *, UINTN *, void *);
  EFI_STATUS (*Write)(struct EFI_FILE *, UINTN *, void *);
  void *GetPosition, *SetPosition, *GetInfo, *SetInfo;
  EFI_STATUS (*Flush)(struct EFI_FILE *);
} EFI_FILE;

typedef struct SIMPLE_FS {
  UINT64 Revision;
  EFI_STATUS (*OpenVolume)(struct SIMPLE_FS *, EFI_FILE **);
} SIMPLE_FS;

/* PI I2C master */
typedef struct { UINT32 Flags; UINT32 LengthInBytes; UINT8 *Buffer; } EFI_I2C_OPERATION;
typedef struct { UINTN OperationCount; EFI_I2C_OPERATION Operation[2]; } I2C_PACKET2;
#define I2C_FLAG_READ 1
typedef struct I2C_MASTER {
  void *SetBusFrequency;
  void *Reset;
  EFI_STATUS (*StartRequest)(struct I2C_MASTER *, UINTN, void *, EFI_EVENT, EFI_STATUS *);
  void *I2cControllerCapabilities;
} I2C_MASTER;

/* CIX: Silicon/CIX/Sky1/Include/Protocol/I2cDevicePath.h, PdProtocol.h, PdLib.h */
#pragma pack(1)
typedef struct {
  UINT8 Type, SubType, Length[2];
  EFI_GUID Guid;
  UINT64 MmioBase;
  UINT8 Bus;
} CIX_I2C_DEVICE_PATH;
#pragma pack()

typedef struct { UINT32 Orientation; UINT32 Mode; } TYPEC_PORT_STATE; /* two C enums */
typedef struct {
  UINT8 (*GetPdDeviceCount)(void);
  EFI_STATUS (*SetPhyReadyForAlertIRQ)(UINT8);
  EFI_STATUS (*GetPortState)(UINT8, TYPEC_PORT_STATE *);
} CIX_PD_PROTOCOL;

static EFI_GUID I2cMasterGuid   = {0xcd72881f, 0x45b5, 0x4feb, {0x98, 0xc8, 0x31, 0x3d, 0xa8, 0x11, 0x74, 0x62}};
static EFI_GUID DevicePathGuid  = {0x09576e91, 0x6d3f, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID LoadedImageGuid = {0x5b1b31a1, 0x9562, 0x11d2, {0x8e, 0x3f, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID SimpleFsGuid    = {0x964e5b22, 0x6459, 0x11d2, {0x8e, 0x39, 0x00, 0xa0, 0xc9, 0x69, 0x72, 0x3b}};
static EFI_GUID CixI2cPathGuid  = {0x85127a3c, 0x3f52, 0xa0f8, {0x3b, 0xe8, 0x03, 0xd5, 0xcc, 0x56, 0x26, 0x6f}};
static EFI_GUID CixPdGuid       = {0x0ca5cc68, 0x66c7, 0x4e45, {0xa3, 0xf0, 0xe5, 0x3c, 0xc6, 0xdb, 0x51, 0x9a}};

/* compiler helpers */
void *memset(void *d, int c, UINTN n) { UINT8 *p = d; while (n--) *p++ = (UINT8)c; return d; }
void *memcpy(void *d, const void *s, UINTN n) { UINT8 *p = d; const UINT8 *q = s; while (n--) *p++ = *q++; return d; }

static EFI_SYSTEM_TABLE *ST;
static EFI_BOOT_SERVICES *BS;

/* output: screen + a copy for the file */
static char LogBuf[16384];
static UINTN LogLen;

static void puts_a(const char *s)
{
  CHAR16 w[256];
  UINTN i = 0;
  for (; *s; s++) {
    if (LogLen < sizeof(LogBuf)) LogBuf[LogLen++] = *s;
    if (*s == '\n') w[i++] = '\r';
    w[i++] = (CHAR16)(UINT8)*s;
    if (i >= 250) { w[i] = 0; ST->ConOut->OutputString(ST->ConOut, w); i = 0; }
  }
  w[i] = 0;
  if (i) ST->ConOut->OutputString(ST->ConOut, w);
}

static void hex(UINT64 v, int digits)
{
  char b[20];
  int i;
  for (i = digits - 1; i >= 0; i--) { b[i] = "0123456789abcdef"[v & 15]; v >>= 4; }
  b[digits] = 0;
  puts_a(b);
}

static void dec(UINT64 v)
{
  char b[24];
  int i = 23;
  b[i] = 0;
  do { b[--i] = (char)('0' + v % 10); v /= 10; } while (v);
  puts_a(b + i);
}

static void status(EFI_STATUS s)
{
  if (!s) { puts_a("Success"); return; }
  switch (s & 0xff) {
  case 2: puts_a("InvalidParameter"); break;
  case 3: puts_a("Unsupported"); break;
  case 5: puts_a("BufferTooSmall"); break;
  case 6: puts_a("NotReady"); break;
  case 7: puts_a("DeviceError"); break;
  case 14: puts_a("NotFound"); break;
  case 16: puts_a("NoResponse"); break;
  case 18: puts_a("Timeout"); break;
  default: break;
  }
  puts_a(" (0x"); hex(s, 16); puts_a(")");
}

static int guid_eq(EFI_GUID *a, EFI_GUID *b)
{
  UINT8 *p = (UINT8 *)a, *q = (UINT8 *)b;
  for (int i = 0; i < 16; i++) if (p[i] != q[i]) return 0;
  return 1;
}

static I2C_MASTER *Bus[8];
static UINT64 BusMmio[8];

static void find_buses(void)
{
  UINTN n = 0;
  EFI_HANDLE *h = NULL;
  EFI_STATUS s = BS->LocateHandleBuffer(2 /* ByProtocol */, &I2cMasterGuid, NULL, &n, &h);
  puts_a("I2C masters: "); status(s); puts_a(", "); dec(n); puts_a(" handles\n");
  if (EFI_ERROR(s)) return;
  for (UINTN i = 0; i < n; i++) {
    CIX_I2C_DEVICE_PATH *dp = NULL;
    I2C_MASTER *m = NULL;
    if (EFI_ERROR(BS->HandleProtocol(h[i], &DevicePathGuid, (void **)&dp)) || !dp) continue;
    if (dp->Type != 1 || dp->SubType != 4 || !guid_eq(&dp->Guid, &CixI2cPathGuid)) {
      puts_a("  handle "); dec(i); puts_a(": not a CIX I2C path (type "); dec(dp->Type);
      puts_a(" sub "); dec(dp->SubType); puts_a(")\n");
      continue;
    }
    BS->HandleProtocol(h[i], &I2cMasterGuid, (void **)&m);
    puts_a("  bus "); dec(dp->Bus); puts_a(" mmio 0x"); hex(dp->MmioBase, 8); puts_a("\n");
    if (dp->Bus < 8) { Bus[dp->Bus] = m; BusMmio[dp->Bus] = dp->MmioBase; }
  }
  BS->FreePool(h);
}

/* write-then-read, the way Cs32g051PdLib's I2C_Block_Read does it */
static EFI_STATUS wr_rd(int bus, UINTN addr, UINT8 *w, UINT32 wl, UINT8 *r, UINT32 rl)
{
  I2C_PACKET2 p;
  int k = 0;
  if (!Bus[bus]) return 0x800000000000000eULL; /* NotFound */
  memset(&p, 0, sizeof(p));
  if (wl) { p.Operation[k].Flags = 0; p.Operation[k].LengthInBytes = wl; p.Operation[k].Buffer = w; k++; }
  p.Operation[k].Flags = I2C_FLAG_READ; p.Operation[k].LengthInBytes = rl; p.Operation[k].Buffer = r; k++;
  p.OperationCount = k;
  return Bus[bus]->StartRequest(Bus[bus], addr, &p, NULL, NULL);
}

static void pd_protocol(void)
{
  CIX_PD_PROTOCOL *pd = NULL;
  EFI_STATUS s = BS->LocateProtocol(&CixPdGuid, NULL, (void **)&pd);
  static const char *ori[] = {"NONE", "NORMAL", "REVERSE"};
  static const char *mode[] = {"SAFE", "USB", "DP_C", "DP_D", "DP_E", "DP_F"};
  puts_a("PdDxe protocol: "); status(s); puts_a("\n");
  if (EFI_ERROR(s) || !pd) return;
  UINT8 n = pd->GetPdDeviceCount();
  puts_a("  PD devices: "); dec(n); puts_a("\n");
  for (UINT8 i = 0; i < n && i < 4; i++) {
    TYPEC_PORT_STATE st = {0xff, 0xff};
    s = pd->GetPortState(i, &st);
    puts_a("  port "); dec(i); puts_a(": "); status(s);
    puts_a(", orientation "); dec(st.Orientation);
    if (st.Orientation < 3) { puts_a(" "); puts_a(ori[st.Orientation]); }
    puts_a(", mode "); dec(st.Mode);
    if (st.Mode < 6) { puts_a(" "); puts_a(mode[st.Mode]); }
    puts_a("\n");
  }
  puts_a("  (fallback when the chip can't be read: PcdTypecPortDefaultModes {3,4,1,4}, orientation NORMAL)\n");
}

static void data_status(void)
{
  for (int t = 1; t <= 3; t++) {
    UINT8 reg = 0x5f, d[6] = {0};
    EFI_STATUS s = wr_rd(5, 0x51, &reg, 1, d, 6);
    puts_a("I2C5 0x51 reg 0x5f, try "); dec(t); puts_a(": "); status(s);
    if (!EFI_ERROR(s)) {
      puts_a(" data");
      for (int i = 0; i < 6; i++) { puts_a(" "); hex(d[i], 2); }
    }
    puts_a("\n");
    BS->Stall(20000);
  }
}

static void scan(int bus)
{
  int found = 0;
  puts_a("I2C"); dec(bus); puts_a(" scan 0x08-0x77 (1-byte read):");
  for (UINTN a = 0x08; a <= 0x77; a++) {
    UINT8 b;
    if (!EFI_ERROR(wr_rd(bus, a, NULL, 0, &b, 1))) { puts_a(" "); hex(a, 2); found++; }
  }
  if (!found) puts_a(" none");
  puts_a("\n");
}

static void regs(int bus)
{
  /* Cadence I2C: CR, SR, ADDR, (0x0c DATA skipped: reading pops the FIFO), ISR, XFER_SIZE, SLV_PAUSE, TIME_OUT, IMR, 0x24, 0x28, GLITCH 0x2c */
  static const UINT32 off[] = {0x00, 0x04, 0x08, 0x10, 0x14, 0x18, 0x1c, 0x20, 0x24, 0x28, 0x2c};
  if (!BusMmio[bus]) return;
  puts_a("I2C"); dec(bus); puts_a(" registers @0x"); hex(BusMmio[bus], 8); puts_a(":");
  for (unsigned i = 0; i < sizeof(off) / sizeof(off[0]); i++) {
    volatile UINT32 *r = (volatile UINT32 *)(UINTN)(BusMmio[bus] + off[i]);
    puts_a(" "); hex(off[i], 2); puts_a("="); hex(*r, 8);
  }
  puts_a("\n");
}

static void save(EFI_HANDLE image)
{
  EFI_LOADED_IMAGE *li = NULL;
  SIMPLE_FS *fs = NULL;
  EFI_FILE *root = NULL, *f = NULL;
  static CHAR16 name[] = L"\\EFI\\o6n\\pdprobe-1.txt";
  EFI_STATUS s;
  int slot = sizeof(L"\\EFI\\o6n\\pdprobe-") / 2 - 1;

  if (EFI_ERROR(BS->HandleProtocol(image, &LoadedImageGuid, (void **)&li)) ||
      EFI_ERROR(BS->HandleProtocol(li->DeviceHandle, &SimpleFsGuid, (void **)&fs)) ||
      EFI_ERROR(fs->OpenVolume(fs, &root))) {
    puts_a("could not open the ESP, nothing saved\n");
    return;
  }
  for (CHAR16 c = '1'; c <= '9'; c++) {
    name[slot] = c;
    if (EFI_ERROR(root->Open(root, &f, name, 1 /* read */, 0))) break;
    root->Close(f);
    f = NULL;
    if (c == '9') { puts_a("pdprobe-1..9.txt all exist, nothing saved\n"); root->Close(root); return; }
  }
  s = root->Open(root, &f, name, 0x8000000000000003ULL /* create|rw */, 0);
  if (!EFI_ERROR(s)) {
    UINTN n = LogLen;
    s = f->Write(f, &n, LogBuf);
    f->Flush(f);
    f->Close(f);
  }
  root->Close(root);
  ST->ConOut->OutputString(ST->ConOut, L"saved to ");
  ST->ConOut->OutputString(ST->ConOut, name);
  ST->ConOut->OutputString(ST->ConOut, L": ");
  LogLen = sizeof(LogBuf); /* don't log the status line into the file */
  status(s);
  puts_a("\n");
}

EFI_STATUS efi_main(EFI_HANDLE image, EFI_SYSTEM_TABLE *st)
{
  ST = st;
  BS = st->BootServices;

  puts_a("\npdprobe 1 - USB-C PD chip on I2C5, O6N\n");
  puts_a("firmware revision 0x"); hex(st->FirmwareRevision, 8); puts_a("\n");
  find_buses();
  pd_protocol();
  data_status();
  scan(5);
  scan(7);
  regs(5);
  regs(7);
  save(image);

  ST->ConOut->OutputString(ST->ConOut, L"\r\nPress any key to return.\r\n");
  {
    UINTN idx;
    EFI_INPUT_KEY k;
    BS->WaitForEvent(1, &ST->ConIn->WaitForKey, &idx);
    ST->ConIn->ReadKeyStroke(ST->ConIn, &k);
  }
  return 0;
}
