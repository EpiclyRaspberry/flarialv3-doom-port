# DOOM for Flarial V3 (Pure AngelScript) — `gpu-renderer` Branch

> [!IMPORTANT]
> You are viewing the experimental **`gpu-renderer`** branch, which adds **Hardware GPU-Accelerated 3D Rendering** (`GPU 3D Fast (Flat)` and `GPU 3D Texel-Grid (Baked)`) on top of the authentic software renderer.
> For the stable software-only release, see the [`main`](https://github.com/EpiclyRaspberry/flarialv3-doom-port/tree/main) branch.

A complete, self-contained **pure AngelScript** port of the DOOM engine running directly inside **Flarial V3** for Minecraft: Bedrock Edition (works on both **Direct3D 11** and **Direct3D 12**, with zero native C++ DLLs required).

Based on the original **Flarial V2 (`dll-oss`)** DOOM module and [`doomgeneric`](https://github.com/ozkl/doomgeneric), re-implemented from scratch in AngelScript to run natively inside Flarial V3's scripting engine.

---

## Features

- **Full DOOM Engine in Pure AngelScript**: 3D BSP renderer (walls, flats, sky, sprites, weapon psprites, Spectre fuzz, lighting/colormaps), physics & collision, doors/lifts/crushers/teleports/switches, monster AI, pickups, interactive menus, status bar, HUD messages, automap, intermission & finale screens, screen wipe, classic cheats, and persistent savegames (stored via Flarial's `scriptStore`).
- **Movable & Resizable Overlay**: Drag and resize the DOOM window directly in Flarial's HUD Editor.
- **Selectable Internal Resolutions**: From classic `160×100` and `320×200` all the way up to `1280×800` (4× native).
- **Companion Input Release Module (`DOOM Control Release`)**: Instantly return keyboard/mouse control to Minecraft at any time without hiding DOOM.
- **Bring Your Own WAD**: Supports `DOOM.WAD` (*The Ultimate Doom*), `DOOM1.WAD` (Shareware), `DOOM2.WAD`, and `FREEDOOM1.WAD` / `FREEDOOM2.WAD`.

---

## Warnings & Important Notes

> [!WARNING]
> **No WAD files are included in this repository.**
> Original DOOM WAD files (`DOOM.WAD`, `DOOM2.WAD`) are copyrighted by id Software / ZeniMax Media. You must provide your own legally obtained IWAD (or use the free, open-source [Freedoom](https://freedoom.github.io/) `FREEDOOM1.WAD` / `FREEDOOM2.WAD` or the shareware `DOOM1.WAD`).

> [!WARNING]
> **Hi-Res Performance (`640×400` and above):**
> The DOOM software renderer runs inside interpreted AngelScript on the CPU.
> - **`320×200` (High)** is the recommended default.
> - **`160×200` (Low)** and **`160×100` (Fast)** give higher FPS on slower CPUs.
> - **`640×400` (2×)**, **`960×600` (3×)**, and **`1280×800` (4×)** render 4×–16× as many pixels per frame and are **very CPU-heavy** — expect significantly lower FPS in Minecraft while using them.

> [!NOTE]
> **Audio:** Flarial V3's scripting sandbox does not expose raw PCM audio streaming, so the plugin runs silently on its own. To enable full stereo **DOOM SFX & MUS music**, compile and run the included cross-platform [`audio_helper/main.cpp`](audio_helper/main.cpp) tool (see [Optional: External Audio Helper](#optional-external-audio-helper-sfx--music) below).

---

## Optional: External Audio Helper (SFX & Music)

Instead of streaming raw PCM, the DOOM plugin writes lightweight SFX/music events (lump name, volume, stereo pan) to Flarial's script store (`doom_audio.json`). The included C++17 helper ([`audio_helper/main.cpp`](audio_helper/main.cpp)) watches that file, reads the actual `DS*` DMX sound effects and `D_*` MUS music tracks directly from your local `DOOM.WAD`, and plays 16-channel stereo SFX + synthesized DOOM music via **SDL2**.

### Using Prebuilt Release Binaries (Easiest)
Download from the [**Releases**](https://github.com/EpiclyRaspberry/flarialv3-doom-port/releases/latest) page:
- **Windows:** Download **`doom_audio_helper-windows-x86_64.zip`**, extract `doom_audio_helper.exe` and `SDL2.dll` into the same folder, and run:
  ```powershell
  .\doom_audio_helper.exe --iwad "C:\path\to\DOOM.WAD"
  ```
- **Linux:** Download **`doom_audio_helper-linux-x86_64`**, make it executable (`chmod +x doom_audio_helper-linux-x86_64`), and run:
  ```bash
  ./doom_audio_helper-linux-x86_64 --iwad /path/to/DOOM.WAD
  ```

### Compiling from Source with `g++`

#### Windows (MSYS2 / MinGW-w64)
1. Install [MSYS2](https://www.msys2.org/) and open the **MSYS2 UCRT64** terminal.
2. Install `g++` and SDL2:
   ```bash
   pacman -S --needed mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-SDL2 mingw-w64-ucrt-x86_64-pkgconf
   ```
3. Compile `doom_audio_helper.exe`:
   ```bash
   g++ -std=c++17 -O2 audio_helper/main.cpp -o doom_audio_helper.exe $(pkg-config --cflags --libs sdl2)
   ```
   *(If running `doom_audio_helper.exe` from PowerShell/cmd outside MSYS2, make sure `C:\msys64\ucrt64\bin` is in your `PATH` or copy `SDL2.dll` next to `doom_audio_helper.exe`.)*

#### Linux (GCC / `g++`)
1. Install `g++` and SDL2 development headers:
   - **Arch / CachyOS / Manjaro:** `sudo pacman -S gcc sdl2 pkgconf`
   - **Ubuntu / Debian:** `sudo apt install g++ libsdl2-dev pkg-config`
   - **Fedora:** `sudo dnf install gcc-c++ SDL2-devel pkgconf-pkg-config`
2. Compile `doom_audio_helper`:
   ```bash
   g++ -std=c++17 -O2 audio_helper/main.cpp -o doom_audio_helper $(pkg-config --cflags --libs sdl2)
   ```

### Running the Audio Helper

**Windows (PowerShell / cmd):**
```powershell
.\doom_audio_helper.exe --iwad "C:\path\to\DOOM.WAD"
```
*(Automatically watches `%APPDATA%\flarial\script-store\doom-v3\doom_audio.json`. Pass `--watch <path>` to override.)*

**Linux:**
```bash
./doom_audio_helper --iwad /path/to/DOOM.WAD --watch /path/to/flarial/script-store/doom-v3/doom_audio.json
```

**Quick self-test** (verifies SDL2 audio + WAD loading without launching Minecraft):
```bash
./doom_audio_helper --iwad /path/to/DOOM.WAD --test-sfx DSPISTOL --test-mus D_E1M1
```

Make sure **External Audio Helper** is enabled in the DOOM module's **Audio** settings in Flarial V3.

---

## Windows Installation Guide

### Option A: Using Prebuilt Release Downloads (Recommended — No Python Needed)

1. Go to the [**Releases**](https://github.com/EpiclyRaspberry/flarialv3-doom-port/releases/latest) page and download:
   - **`flarialv3-doom-plugin-v1.0.0.zip`**
   - **`pack_wad-windows-x86_64.exe`**
   - *(Optional, for SFX & Music)* **`doom_audio_helper-windows-x86_64.zip`**
2. Extract **`flarialv3-doom-plugin-v1.0.0.zip`** so that the `doom` folder lands directly inside Flarial's plugins folder:
   ```text
   %APPDATA%\flarial\plugins\doom\
   ```
   *(Verify that `%APPDATA%\flarial\plugins\doom\meta.json` exists.)*
3. Flarial V3 enforces a **4 MiB per-file limit** on embedded plugin resources. Run **`pack_wad-windows-x86_64.exe`** in PowerShell or Command Prompt to split your legal WAD (`DOOM.WAD`, `DOOM1.WAD`, `DOOM2.WAD`, or `FREEDOOM1.WAD`) into `<= 4 MiB` chunks and update `meta.json`:

   **PowerShell:**
   ```powershell
   .\pack_wad-windows-x86_64.exe "C:\path\to\DOOM.WAD" "$env:APPDATA\flarial\plugins\doom"
   ```

   **Command Prompt (cmd.exe):**
   ```bat
   pack_wad-windows-x86_64.exe "C:\path\to\DOOM.WAD" "%APPDATA%\flarial\plugins\doom"
   ```
4. *(Optional, for audio)* Extract **`doom_audio_helper-windows-x86_64.zip`** (`doom_audio_helper.exe` + `SDL2.dll`) into any folder and run it while playing:
   ```powershell
   .\doom_audio_helper.exe --iwad "C:\path\to\DOOM.WAD"
   ```
5. Launch Minecraft with **Flarial V3**, reload scripts (**F6** / Plugins menu), and enable **DOOM**!
   - *(Recommended)* Bind a hotkey to **DOOM Control Release** so you can toggle input between DOOM and Minecraft at any time.
   - Open Flarial's **HUD Editor** to drag and resize the DOOM window.

---

### Option B: Installing from Source (Python 3.10+ or `g++`)

#### Prerequisites
1. **Minecraft: Bedrock Edition** with **Flarial V3** installed.
2. **Python 3.10+** ([python.org/downloads](https://www.python.org/downloads/) — check **"Add Python to PATH"**) **or** a C++17 `g++` compiler (to compile [`tools/pack_wad.cpp`](tools/pack_wad.cpp)).
3. A legal DOOM IWAD file (`DOOM.WAD`, `DOOM1.WAD`, `DOOM2.WAD`, or `FREEDOOM1.WAD`).

#### Step 1: Download this repository
Clone with Git or click **Code → Download ZIP** and extract it:

```powershell
git clone https://github.com/EpiclyRaspberry/flarialv3-doom-port.git
cd flarialv3-doom-port
```

#### Step 2: Pack your WAD & install the plugin
Open **PowerShell** or **Command Prompt** in the repository folder and run:

**PowerShell:**
```powershell
python tools\pack_wad.py "C:\path\to\DOOM.WAD" plugin --install "$env:APPDATA\flarial\plugins\doom"
```

**Command Prompt (cmd.exe):**
```bat
python tools\pack_wad.py "C:\path\to\DOOM.WAD" plugin --install "%APPDATA%\flarial\plugins\doom"
```

*(Replace `C:\path\to\DOOM.WAD` with the actual path to your WAD file. On Linux, you can also use the prebuilt `pack_wad-linux-x86_64` binary or compile `tools/pack_wad.cpp` with `g++ -std=c++17 -O2 tools/pack_wad.cpp -o pack_wad`.)*

When it succeeds, you should see output similar to:
```text
Packed DOOM.WAD (IWAD, 2306 lumps, 12,408,292 bytes) into 3 chunks in plugin\assets
Updated plugin\meta.json (4 resource entries)
Installed plugin to C:\Users\<You>\AppData\Roaming\flarial\plugins\doom
```

#### Step 3: Load & Enable in Flarial V3
1. Launch Minecraft with **Flarial V3**.
2. Open the Flarial menu → **Plugins / Scripts** and click **Reload** (or press **F6** if already in-game).
3. Enable the **DOOM** module!
4. *(Recommended)* Bind a convenient hotkey to the **DOOM Control Release** module so you can toggle keyboard/mouse capture between DOOM and Minecraft at any time.
5. Open Flarial's **HUD Editor** to drag and resize the DOOM screen wherever you like.

---

## Controls

You can switch between **Classic (Arrows)** and **WASD + Mouse** in the **DOOM** module settings.

### Classic (Arrows)
| Action | Key |
| :--- | :--- |
| Move Forward / Back | `Up` / `Down` |
| Turn Left / Right | `Left` / `Right` |
| Strafe | `Alt` + `Left`/`Right` or `,` / `.` |
| Fire | `Ctrl` |
| Use / Open Doors / Switches | `Space` |
| Run | `Shift` |
| Weapons | `1` – `7` |
| Automap | `Tab` |
| Menu / Back | `Escape` |
| Menu Select | `Enter` |

### WASD + Mouse
| Action | Key |
| :--- | :--- |
| Move / Strafe | `W` / `A` / `S` / `D` |
| Turn Left / Right | `Left`/`Right` or `Q`/`E` |
| Fire | `Left Click` or `Ctrl` |
| Use / Open Doors / Switches | `F` or `Space` |
| Run | `Shift` |
| Weapons | `1` – `7` |
| Automap | `Tab` |
| Menu / Back | `Escape` |

### Function Keys & Classic Cheats
- **`F5`**: Cycle internal resolution / detail mode in-game.
- **`F11`**: Cycle gamma correction (0–4).
- **`-` / `=`**: Shrink / expand 3D viewport size (toggle status bar).
- **Classic Cheats** *(type directly during gameplay)*: `iddqd` (God mode), `idkfa` (All weapons, ammo & keys), `idfa` (All weapons & ammo), `idclip` / `idspispopd` (No-clip), `idchoppers` (Chainsaw), `iddt` (Automap reveal), `idclevXY` (Warp to level `E X M Y` or `MAP XY`).

---

## Resolution & Detail Modes

Configurable in the **DOOM** module settings (`Detail Mode`) or in-game via `F5` / `Options -> Detail`:

| Mode | Internal Resolution | Notes |
| :--- | :--- | :--- |
| `High (320×200)` | `320 × 200` | **Default.** Authentic DOOM resolution, best balance of sharpness and FPS. |
| `Low (160×200)` | `160 × 200` | Classic DOOM low-detail mode (2× wide columns). Faster. |
| `Fast (160×100)` | `160 × 100` | 2×2 pixel blocks. Fastest software mode. |
| `Hi-Res 2x (640×400) [Heavy]` | `640 × 400` | 4× pixels. Heavy CPU load. |
| `Ultra 3x (960×600) [Very Heavy]` | `960 × 600` | 9× pixels. Very heavy CPU load. |
| `Max 4x (1280×800) [Extreme]` | `1280 × 800` | 16× pixels. Extreme CPU load; mainly for screenshots/testing. |
| `GPU 3D Fast (Flat)` | **Native Monitor Res** | Hardware GPU 3D flat-shaded mode (1 cached VRAM chunk for E1M1). Blazing fast. |
| `GPU 3D Texel-Grid (Baked)` | **Native Monitor Res** | Hardware GPU 3D with WAD wall textures baked as `8×8` colored texel quads in VRAM. |

---

## How the GPU 3D Scripting Sorcery Works

Flarial V3's AngelScript sandbox does **not** expose custom shaders, compute shaders, `createTexture(rgba)` pixel uploads, or UV coordinates on `WorldVertex` — only untextured, vertex-colored `WorldMesh` buffers (`WorldVertex(position, color)`) and `pushViewMat` / `pushProjMat` inside `overUiTransaction`.

To offload DOOM's 3D rendering to the GPU anyway in pure AngelScript ([`plugin/src/30_GpuRenderer.as`](plugin/src/30_GpuRenderer.as)), this branch chains together seven graphics tricks:

1. **Zero-Cost Hardware Depth-Scissor Masking (`alpha = 0, depthWrite = true`)**
   `overUiTransaction` has no GPU scissor-rect API, so 3D triangles crossing the edge of the movable DOOM window would normally bleed over Minecraft. Before pushing 3D matrices, we draw **4 completely invisible quads** (`alpha = 0`, `alphaBlend = true`, `depthWrite = true`) covering the screen *outside* the DOOM box at `z = 0.01` (`z_ndc = 0.0001`). Minecraft's pixels remain 100% untouched, while the hardware depth buffer outside the DOOM box is locked to `0.0001` — so the GPU automatically clips any 3D triangle that pokes outside the DOOM window! Inside the box, a sky gradient quad at `z = 99.9` (`z_ndc = 0.999`) clears viewport depth and paints the DOOM sky.
2. **Custom LH_ZO Viewport-Mapped Perspective Matrix**
   We build a Left-Handed Zero-to-One perspective matrix (`z_ndc ∈ [0.01, 0.99]`) matching DOOM's exact 90° horizontal FOV and fold the movable/resizable DOOM window's NDC rectangle `(cx, cy, sx, sy)` directly into the projection matrix, pushed via `pushProjMat` + `pushViewMat`.
3. **Watertight BSP-Clipped Subsector Floors & Ceilings**
   DOOM subsectors are convex, but their `Seg`s don't always form closed loops. On level load, we walk DOOM's `BspNode` tree and recursively Sutherland-Hodgman clip a root map bounding box against every partition line and every `Seg` in each `SubSector`, producing watertight triangle-fanned floors and ceilings (skipping `F_SKY1` ceilings so the GPU sky backdrop shows through).
4. **Baked Texel-Grid VRAM Meshes (`drawCachedMesh`)**
   Without UVs or custom textures, `GPU 3D Texel-Grid` subdivides every wall into `8×8` map-unit colored quads sampled from the actual WAD textures (preserving computer panels, techwalls, bricks, doors, and transparent midtexture grates) and bakes them **once on level load** into `<= 14,000`-quad `WorldMesh` chunks (staying safely under the 65,536-vertex per-draw limit). Every frame, `R_RenderPlayerView` is skipped completely and the CPU just issues a handful of `drawCachedMesh()` calls.
5. **Lazy Dynamic-Sector Promotion**
   All sectors start in the static VRAM cache. Whenever a door opens, an elevator moves, a crusher activates, or a light blinks, that sector is lazily promoted to a separate dynamic `WorldMesh` that only re-uploads on frames when its height or light changes — keeping ~98% of the map untouched in VRAM.
6. **Cached RLE Pixel-Art 3D Sprite Billboards**
   Each WAD sprite lump is decoded once into a downsampled (`<= 20×20`) horizontal-RLE quad template and emitted per-frame as a 3D camera-facing billboard in world space, sorted automatically by the hardware Z-buffer (supporting 8-angle rotations, fullbright frames, and Spectre shadows).
7. **Ortho 2D Weapon & Hashed 32px Status Bar**
   After popping the 3D matrices, the player's weapon PSprite (RLE-decoded directly from the WAD patch) and the bottom 32px status bar (hashed & cached) are drawn in 2D ortho on top — with zero full-screen software framebuffer clears.

---

## Troubleshooting & Logs

- **Plugin didn't load / "WAD not found":** Make sure you ran `tools/pack_wad.py` and that `%APPDATA%\flarial\plugins\doom\assets\wad_0.bin` exists alongside `meta.json`.
- **Stuck with controls in DOOM:** Enable/toggle **DOOM Control Release** in Flarial's module list (or press its keybind) to immediately hand input back to Minecraft.
- **Inspecting diagnostic logs:** The plugin writes structured logs to Flarial's script store (`%APPDATA%\flarial\script-store\doom-v3\doom_log.json`). You can print them cleanly with:
  ```powershell
  python tools\read_log.py
  ```

---

## Credits & License

- Original DOOM engine by **id Software** (1993).
- Based on [`doomgeneric`](https://github.com/ozkl/doomgeneric) and inspired by the original **Flarial V2 (`dll-oss`)** DOOM module implementation.
- Licensed under the **GNU General Public License v2.0** — see [LICENSE](LICENSE) for full terms.
