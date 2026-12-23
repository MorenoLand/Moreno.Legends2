# Native audio data

`tools/audio.py` reads the extracted PAL `SLES_035.56`, `COMMON/INIT.BIN`, `COMMON/TITLE.BIN`, `DAT/ST0F.BIN`, `DAT/ST0F00.BIN` and `DAT/ST0F01.BIN` from `build/disc-assets`. Its `export_audio(cue=None)` API returns the generated manifest; the CLI accepts `--cue`. Run `python tools/audio.py audio` after disc extraction. FFmpeg must be on PATH.

## Sound banks

Type-5 headers store physical slot at `+0x0C`, logical ID at `+0x0E`, SPU offset at `+0x10`, metadata length at `+0x14`, waveform length at `+0x18` and program count at `+0x1C`. Metadata starts at header `+0x30`; waveform bytes start at the next `0x800` sector after metadata. Programs have eight-byte headers followed by exactly sixteen twenty-byte tone records per program. The native loader is SLES `0x800186C4` / `0x80019798` / `0x800198BC`.

INIT's bank is at file `0x9800`, with metadata at `0x9830` and waveform bytes at `0xA000`. Native SPU upload and tone relocation add the same physical bank base (`0x1010` for slot zero); sample offsets retain eight-byte address granularity. Samples use sixteen-byte PS1 ADPCM blocks, twenty-eight decoded samples per block and native loop/end flags.

SLES `0x8001F000` selects eight-byte sound descriptors. Direct sound `0x95` is descriptor `0000015217000000` at RAM `0x80069A24`: physical slot zero, program one, tone five, voice twenty-three. Native `0x8001EB4C` uses tone byte `+0x0A` plus descriptor note delta as the requested note. `0x8001F044` subtracts tone center byte `+8` and calls `0x8001F2A0`, interpolating tone fine byte `+9`. The sample clock is `44100 * pitch / 4096`.

Original driver execution for `0x95` produced requested note 65, tone center 89 and SPU pitch 1024 (11025 Hz). The source waveform is file `0x18260`, 1056 encoded bytes and 1848 decoded frames. Constructor/uploader execution confirmed SPU base `0x1010`, original tone bytes and waveform upload beginning at file `0xA000`; no sample-offset correction is applied. Capture provenance is generated at `build/audio/buster-native-pitch.json` and `build/audio/buster-native-upload.json`.

Effects use the reference SPU integer ADPCM predictor/history/clamp, four-tap Gaussian table and ADSR divider/rate stepping at 44100 Hz. Native pitch advances the source counter; it does not become a Godot interpolation rate. Cue `0x95` produces a 44100-Hz sound (stored as Ogg Vorbis) with 7392 frames and the same 0.167619-second duration. This cue belongs to the kick/melee actor, not the Buster. Dry effects retain the native non-positional level in manifest `gain`/`volume_db` (see Effect mixer); wet variants bake that gain before processing the native reverb registers. The exporter preserves existing effect import settings except for setting `compress/mode=0`, keeping the rendered PCM instead of QOA. The actual Buster uses cue `0x9A`.

## Actor sound events

| Event | Sound ID | Native call |
| --- | --- | --- |
| Footstep | `0x91` | GAME `0x800CC8C8`, animation event bit `0x80` |
| Jump | `0x92` | GAME `0x800C787C` |
| Land | `0x93` | GAME `0x800C81E8` |
| Kick/melee actor-zero emission | `0x95` | GAME `0x800D0298` |
| Buster actor-one emission | `0x9A` | GAME `0x800D07CC`–`0x800D07E8` |
| Menu navigation | `0x80` | DEMO `0x800AD904` |
| Menu confirmation | `0x81` | DEMO `0x800AD750` |
| Menu cancellation | `0x82` | DEMO `0x800AD710` |

Run control one has footstep records three and eleven; walk control two has records six and twenty-two. Both action dispatchers `0x800CE5D4` and `0x800CE6F0` allocate actor subtype zero for action ID one, the kick. SLES actor dispatch table `0x8006B3A0[0]` selects GAME `0x800D0194`; state zero selects `0x800D01F4`, which plays `0x95` at the cached player root coordinates `+0x490/+0x492/+0x494`. Weapon ID two selects the Buster actor `0x800D03D0`, sound `0x9A`, and cached bone-seven muzzle at `+0x4C8/+0x4CA/+0x4CC`. Underwater flags select cue `0xF4` instead.

The class-eight dungeon attack uses cue `0xD4`. Its descriptor at SLES `0x80069C1C` is `0001045230280000`, selecting physical bank one, program four, tone five. That bank is stored in `DAT/ST0F.BIN` at section `0x1C800`; exporting only INIT's bank zero omits this sound.

## Effect mixer

Sound requests are queued and played back in the same frame.
- **Queue:** SLES `0x800200AC` appends a 16-byte request to `0x8009E058` (count `0x80078D04`, 24 maximum; a full queue drops the request).
- **Request variants:**
  - `0x80020160` writes request mode zero, used by menus.
  - `0x800203F4(id, actor)` writes mode two with the actor's integer position, or mode three with no position.
  - `0x80020480(id)` passes the player when the listener is elsewhere; when the player is the listener it passes no position, giving mode three.
- **Dispatch:** the sound update `0x8001D858` pops each request (`0x8001FEC8`). Request kind one (`0x8001DABC`) selects the descriptor through `0x8001F000`; descriptor type zero continues to `0x8001DCD0` / `0x8001DD3C`. Descriptor byte zero bit one forces mode zero.

**Level.** `0x8001EB4C` computes the level `v = bank_volume(bank header +0x1E, slot table 0x80097B10+2) × program byte 1 × (tone byte 6 + descriptor volume delta) / 16129` (0–127). It then squares it: `s = v² × 16383 / 16129` (SPU voice volume, 0x3FFF ≈ unity).

**Pan and distance, by mode:**
- **Mode zero** (`0x8001F348`): left = `s × pan >> 7`, right = `s × (128 − pan) >> 7`, where pan is tone byte 7. A centred tone gives each channel `s/2`.
- **Modes two and three** (`0x8001F7D8`):
  - **Centre:** each channel gets `s × 10812/16383` (0.66).
  - **Off-centre:** let `a` be `ratan2(dx, dz)` minus the listener yaw and `t` = `sin_table[a >> 6] >> 6` (±64). The loud side gets `s × (|t| × 5571/64 + 10812)/16383` and the quiet side `s × (64 − |t|) × 10812/64/16383`; positive `t` makes the left side loud.
  - **Falloff:** both channels scale by `(7000 − d)/7000`. Distance `d` = SquareRoot0 (`0x8005EDC4`) of the 3D integer delta. In mode two, `0x8001FBD0` drops the request outright when `d` ≥ 7001.
- **Listener:** `0x80020E1C` sets it (pointer `0x80078DA4`, yaw pointer `0x80078D7C`). During gameplay the listener is the player (`0x8008C0A0+0x10`, yaw `+0x2A`).
- **Mono:** the mono flag `0x8009C830` replaces every pan law with left = right = `s`, attenuated by distance.

**Output.** `0x8001F044` scales both channels by the SE master byte `0x8007CFB0`/127 and writes them through `SpuSetVoiceVolume` (`0x80056B20`). Volume is fixed when the voice starts.

**Voice allocation.** Descriptor byte 4 bit 5 selects a voice mask, `byte5 << (byte4 & 31)`. For example, `0x152` uses voices 19–23. The mixer starts the lowest voice that is neither keyed on nor releasing (`0x8001EE08`). If none is free, the request is dropped. Otherwise the request uses fixed voice `byte4 & 31`, checked by `0x8001EA64`:
- higher priority (`byte3 & 7`) steals the voice;
- lower priority is dropped;
- equal priority is dropped when `byte3 & 8` is set;
- otherwise equal priority retriggers in mode zero, and in modes two and three only when the new distance is less than 2501 units beyond the stored distance.

**Manifest fields.** Each effect stores:
- `native_level` (`v`) and `voice_volume` (`s`);
- `gain` = mean mode-zero channel level `(left + right)/2/16384`, with `volume_db` = 20·log10 of it;
- `pan` = `(right − left)/(right + left)`.

**Runtime.** `GameAudio.play_sound` uses mode zero and `play_at` uses mode two; both follow these voice rules. Player-centred `_effect` cues use the mode-three centre level.

## Footsteps and stage acoustics

GAME `0x800CC850`–`0x800CC8CC` selects cue `0x90` for animation event `0x40` and cue `0x91` for event `0x80`. Both descriptors use INIT physical bank zero, program one: tone zero has SPU pitch 1323; tone one has pitch 1486. They reference the same ADPCM waveform at INIT file `0x16200`. Across the extracted DAT archives, INIT is the only type-five bank assigned physical slot zero. Terrain flag `player+0xBE` adds the native splash/dust actor through `0x800CCAE8` without replacing the footstep sound ID.

Location changes the original reverb enable flag. SLES `0x8001D7C4` forwards its second argument into `0x8001D834`, storing sound flags at `0x8007CFC2`. SLES `0x8001ED94`–`0x8001EDD4` enables reverb only when the selected tone's byte `+5` is nonzero and sound flag bit zero is set. ST0FT initialization at `0x800E728C` passes one; ST04T/ST05T/ST06T/ST07T pass zero. ST40T `0x800E7588`–`0x800E75AC` additionally enables it in area one and disables it in other areas. `tools/audio.py` extracts these numeric stage rules from the native calls.

The original SPU initializes reverb profile one at SLES `0x8001D6A4`. `0x8001FF68` resolves its descriptor at `0x800696BC`: mode `0x103` selects Studio Medium preset three and clears the work area; left/right output depths are `0x4080`. The 32 native register values come from `0x80071914 + 3*68 + 4`; the work area starts at `0xF6F8*8`. Wet exports run the integer 22050-Hz reflection, comb and all-pass steps of the sound chip and retain their stereo tails. Runtime selection uses `GameAudio.set_stage(stage, area)` and `set_area(area)`; it does not infer an acoustic profile from a room name or choose invented surface recordings.

The reverb runs at 22050 Hz while the voices run at 44100 Hz. The sound chip converts in both directions with a 39-tap FIR filter (published coefficients `-1 0 2 0 -10 0 35 0 -103 0 266 0 -616 0 1332 0 -2960 0 10246 16384 10246 ...`, symmetric): `tools/audio.py REVERB_FIR`. `mix_reverb` is the one implementation for effects and music; it equals a plain sample-by-sample version of the published formula (24000 samples of noise, no difference). Both channels are computed in the same step, the chip works on left and right in alternate 44100 Hz cycles. Each exported effect starts with an empty work area, so simultaneous sounds do not share clipping or history. Tails are trimmed after the output stays below eight signed16 units for a complete work-area period.

## ST0F scores

| Music ID | Archive | Sequence section | Bank section | Logical bank / sequence |
| --- | --- | --- | --- | --- |
| `0x19` | `ST0F00.BIN` | `0x13800` | `0x16800` | 53 / 21 |
| `0x30` | `ST0F01.BIN` | `0x11000` | `0x14000` | 71 / 39 |
| `0x00` | `TITLE.BIN` | `0x23000` | `0x23800` | 32 / 0 |

DEMO `0x800AD690` calls SLES `0x80020210` with title music ID zero. Its descriptor at `0x800696E4` is `3120000200000000`. TITLE's type-nine compressed sequence uses the same native word-LZ format as other compressed sections; it decodes to 3160 bytes, PPQN 48 and initial tempo 400000 microseconds per quarter note. The rendered source score has 425 note-on events and a 29.008322-second loop.

The score uses a custom event stream: status, event payload, then the following variable-length delay. `FF 51` takes exactly three big-endian tempo bytes and then a delay; it has no SMF length byte. `FF 2F 00` ends the stream without another delay. SLES `0x80021EDC` handles these commands, `0x80022054` reads one to four delay bytes, and `0x80020E38` reads initial tempo and PPQN. The tick period is `max(2400000, tempo_microseconds * 1000 // PPQN)` nanoseconds.

The exporter runs the original sequencer (SLES `0x800213A0`, started by `0x80020E38`) on the score and bank and renders the voices from its SPU register writes: note order, voice allocation and stealing, volumes, pans, pitch bends and tempo changes all come from the original code. The sequencer is the event of root counter 2 (`0x80067874`: target 10000, mode `0x248`, system clock / 8), so one step lasts 80000/33868800 s = 2.362 ms while it counts 2.4 ms; the scores play about 1.6 % faster than their nominal length. Voices use the ADPCM, Gaussian and ADSR code of the effects, and the mix of the voices whose tone byte `+5` is set goes through reverb profile one; the sequencer sets the reverb voices without reading sound flag bit zero. The master volume needs no gain of its own: SLES `0x8001D588`..`0x8001D59C` sets it to `0x3FFF` (the register counts double, so this is full scale) and the volume of the disc voice tracks to `0x7FFF` (full scale), and `0x8001D43C` hands both to the sound chip once. The noise of the analogue output is not modelled, and the result has not been compared with a hardware recording.

Scores carry their own loop: controller 99 with value 20 stores the loop start (`0x80021D3C`), the following controller 6 its repeat count (`0x80021CD0`, 127 repeats forever), and controller 99 with value 30 jumps back. At the end of the track `0x80021F54` restarts the score only when bit 0 of descriptor byte 0 is set; the game-over cues `0x0B` and `0x0C` and cue `0x50` play once. Cues `0x11` and `0x13` have repeat count 6: their file holds every repeat up to the end of the track, where the score restarts from the top. A note whose computed volume is zero starts no voice, so a file can hold fewer voices than the score has note-on events; layered tones give more. An exported file runs to the end of the first pass plus the time the notes and reverb of that pass need to fade; `loop_begin_frame` lies one loop length before the end, so the jump lands on the same music.

An area start queues its tune through `0x8001BC4C` (command 7, `0x8001AB80`) and a scene through `0x800201B0`; both end in `0x8001E094`, which ignores a request of lower priority (low three bits of descriptor byte 3) or of equal priority with bit 3 set, and otherwise stops the sequence slot and starts the tune at full volume (`0x80020E38`), also while it fades out. `game_audio.gd` keeps a playing tune when the next area has the same one, and starts it again when it was fading; a re-check of the area rule after a flag change leaves a fade alone. The location picker can enter a stage before the story does, where the rule is `0xFF` (no tune): it gets the first later tune of that area instead.

ST0FT initialization calls `0x8001D7C4` with selector `0x19`; a native room-by-room `0x19` versus `0x30` selection rule has not been established.
