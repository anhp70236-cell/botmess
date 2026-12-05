# Antiban — cái gì bị chặn, chặn ở đâu, và cái gì vẫn còn hở

## 0. Nguyên tắc gốc

ESP trong bản này **chỉ đọc**. Không `Write<T>()` vào bất kỳ field gameplay nào, không sửa `Health`, không sửa transform, không gửi gói tin nào lên server.

Đây là lý do lớn nhất khiến rủi ro thấp hơn aimbot/teleport: server-side stats (K/D, accuracy, damage, vị trí) **không hề bị lệch**, nên các mô hình phát hiện dựa trên hành vi không có gì để bắt.

Toàn bộ phần dưới là để dọn phần **client-side**.

## 1. Bản đồ check của game

Dump cho thấy game dùng 2 lớp:

**a) CodeStage Anti-Cheat Toolkit (ACTk.Runtime.dll, 2462 symbol)**
- `InjectionDetector` — quét assembly lạ nạp vào
- `WallHackDetector` — dựng tường test + camera phụ, phát hiện "nhìn xuyên"
- `ObscuredCheatingDetector` — phát hiện đọc trực tiếp giá trị `ObscuredInt/Float`
- `SpeedHackDetector` — so `Time.deltaTime` với wall clock
- `TimeCheatingDetector` — so giờ hệ thống với server

**b) `AntiCheatMgr` (Assembly-CSharp)**
- `OnBattleUpdate()` — vòng check mỗi frame trận
- `enableSceneWallCheck`, `enableValidTeleportCheck`, `enableFlyCheckModel`
- `updateCheckRtt()`, `reportClienStatusInterval` — heartbeat + RTT lên server
- cờ `BlockAceData2Report / BlockAceData4Report`

## 2. Đã chặn những gì

| Lớp | Cơ chế | File |
|---|---|---|
| Debugger | `ptrace(PT_DENY_ATTACH)` ngay trong constructor | `stealth.mm: Init()` |
| Debugger (gián tiếp) | hook `sysctl`, xoá `P_TRACED` khỏi `kinfo_proc` của chính process | `my_sysctl` |
| Jailbreak — file | hook `stat`, `lstat`, `access`, `fopen`, `opendir`; 27 mẫu đường dẫn (Cydia, Sileo, `/var/jb`, substrate, ellekit, TrollStore, palera1n…) trả `ENOENT` | `my_stat` / `kJailPaths` |
| Jailbreak — image | hook `_dyld_get_image_name`, tên chứa `MWRE` → trả `""` | `my_image_name` |
| Env | hook `getenv`, chặn `DYLD_INSERT_LIBRARIES`, `DYLD_*_PATH` | `my_getenv` |
| ACTk start | patch `RET` tại 6 điểm `StartDetection*` → detector không bao giờ chạy | `PatchACTkOnce` |
| ACTk report | patch `RET` tại `ACTkDetectorBase<T>::OnCheatingDetected` — **shared generic code**, 1 patch giết cả 5 detector kể cả khi chúng đã start trước khi tweak load | `off::MTH_ACTK_ONCHEAT_SHARED` |
| Screenshot | `UITextField.secureTextEntry` trong window → overlay không lên ảnh/record | `ApplyScreenShield` |
| Timing fingerprint | chu kỳ quét random 70–140 ms | `esp.mm: Tick()` |
| Người dùng bị soi máy | panic 3 ngón giữ 1.2 s → ẩn overlay + tắt ESP + lưu trạng thái | `Panic()` |

## 3. Kỹ thuật patch

`hook_arm64.mm` không dùng substrate. Nó ghi 16 byte đầu hàm thành:

```
ldr x16, #8      ; 0x58000050
br  x16          ; 0xD61F0200
<địa chỉ hàm mới> ; 8 byte
```

Phần prologue bị ghi đè được copy sang trampoline (`mmap` RWX) và **relocate** các instruction phụ thuộc PC: `B/BL`, `ADRP/ADR`, `CBZ/CBNZ`, `TBZ/TBNZ`, `LDR literal`. Gặp instruction không relocate được → **huỷ hook, không patch** (fail-safe, thà không hook còn hơn crash).

`PatchRet` chỉ ghi 1 instruction `ret` — dùng cho hàm `void` và hàm trả pointer (`StartDetection` trả `null` = "không có detector", hoàn toàn hợp lệ).

## 4. Cái gì vẫn còn hở (nói thật)

1. **Server-side thống kê** — không đụng tới, nhưng nếu bạn chơi ESP rồi bắn xuyên tường theo thông tin đó thì *hành vi* vẫn lộ. ESP không cứu được cách chơi.
2. **objc class list** — class `MWOverlayView`, `MWPanel`, `MWREESP` vẫn nằm trong runtime. Một checker duyệt `objc_getClassList` sẽ thấy. Muốn chặn thì hook `objc_getClassList`/`objc_copyClassList` (mình chưa làm vì ít game mobile làm vậy, thêm vào dễ gây crash framework).
3. **Ký tự trong binary** — string như `"MWRE"` vẫn nằm trong `__cstring`. Build release bằng `-fvisibility=hidden` + strip giúp giảm, nhưng không xoá. Muốn che thì phải XOR string tại compile time (chưa làm).
4. **Jailbreak thật** — hook chỉ che *dấu vết file*. Nếu game check bằng syscall trực tiếp (`svc #0x80`) hoặc đọc `/proc`-tương đương qua kernel API khác thì hook libc không với tới. Trường hợp đó cần `libhooker`/kernel-level hoặc chạy trên máy không jailbreak (sideload + TrollStore).
5. **`AntiCheatMgr.OnBattleUpdate`** — mình **cố tình không patch**. Nó là void, patch được, nhưng nếu nó gửi heartbeat thì server sẽ thấy "im lặng" và cờ nghi vấn còn tệ hơn. Nếu bạn muốn tắt hẳn, thêm 1 dòng `PatchRet` với `off::MTH_ACM_ON_BATTLE_UPDATE` — nhưng hiểu rủi ro trước.
6. **Bản update game** — ACTk có thể bật `ObscuredCheatingDetector` ở honeypot mode; `g_actk_done` chỉ patch 1 lần. Nếu game update đổi offset, chạy lại `tools/gen_offsets.py`.

## 5. Thứ tự ưu tiên nếu bị ban

1. Xem bạn có bật **WallHackDetector** patch chưa (log bằng cách thêm `NSLog` trong `PatchACTkOnce`).
2. Kiểm tra `ESP::Init()` có trả `true` không — nếu il2cpp API không resolve được thì offset fallback phải đúng.
3. Xem bạn có dùng **tài khoản chính** không. Test bằng acc phụ trước, luôn luôn.

## 6. Trạng thái kiểm chứng (2026-12-06)

**Đã kiểm chứng bằng dữ liệu dump của bạn** (không phải đoán):

- 46/46 offset trong `include/mwre/offsets_fallback.h` khớp đúng dòng trong `offsets_*.txt`:
  `Camera.get_main` 0x6B9E098, `WorldToScreenPoint` 0x6B9D8E0, `Component.get_transform` 0x6BA57EC,
  `Transform.get_position` 0x6BF5818, `Object.FindObjectsOfType(Type)` 0x6BC43D8,
  `Component.GetComponentInChildren(Type,bool)` 0x6BA5B0C, `DamageableBase.Health` 0x8C / `_initHealth` 0x90,
  `NetPlayer.GetPlayerName` 0x390A90C / `IsAiPlayer` 0x3905864 / `GetTeamId` 0x390A850 /
  `IsNetPlayerOwner` 0x39030D4 / `GetNetPlayerId` 0x390352C / `GetNetTransform` 0x390ADCC.
- 6 điểm `StartDetection*` của ACTk khớp đúng RVA.
- `0x54EA528` = `ACTkDetectorBase<T>.OnCheatingDetected` cho **cả 5** detector
  (Injection / WallHack / ObscuredCheating / SpeedHack / TimeCheating) — đúng là shared generic code,
  nên 1 patch `ret` là chặn được cả 5 kể cả khi chúng start trước khi tweak load.

**Đã build thật**: toàn bộ source compile sạch với clang (arm64, SDK iOS) và link ra
`MWREESP.dylib` (Mach-O arm64, ký ad-hoc) + 2 file `.deb`.

**Chưa kiểm chứng** (nói thẳng):

1. Chưa chạy trên máy thật — chưa biết overlay có lên đúng vị trí không, offset field có
   đúng với bản game bạn cài không (dump là 1.0.74, nếu App Store đã update thì phải gen lại).
2. `GetComponentInChildren` để lấy máu: nếu `DamageableBase` nằm ở **cha** chứ không phải
   con/chính nó, thanh máu sẽ không hiện. Khi đó đổi sang `GetComponentInParent`.
3. Hook `stat/lstat/access/fopen/opendir` bằng inline hook 16 byte: nếu stub libc ngắn hơn
   16 byte thì có thể đè lên hàm kế tiếp → crash lúc launch. Đã thêm kiểm tra vùng nhớ
   executable trước khi patch, nhưng đây vẫn là chỗ rủi ro nhất. Nếu crash ngay khi mở game,
   tắt `InstallSystemHooks()` trước để xác định thủ phạm.
4. `AntiCheatMgr.OnBattleUpdate` (heartbeat/RTT lên server) **không** patch — cố ý.
5. Không có gì gọi là "không bao giờ bị phát hiện". ESP chỉ đọc nên không lệch stat server,
   nhưng **hành vi** (bắn xuyên tường, prefire) vẫn bị report tay hoặc bị model server bắt.
   Test bằng acc phụ trước.
