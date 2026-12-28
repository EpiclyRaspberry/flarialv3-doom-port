// ============================================================================
// 00_DoomModule.as — Flarial V3 [module "DOOM"] & [module "DOOM Control Release"]
// ============================================================================

int MapFlarialKeyToDoom(Key k) {
    switch (k) {
        case Key::Enter:     return DKEY_ENTER;
        case Key::Escape:    return DKEY_ESCAPE;
        case Key::Left:      return DKEY_LEFTARROW;
        case Key::Right:     return DKEY_RIGHTARROW;
        case Key::Up:        return DKEY_UPARROW;
        case Key::Down:      return DKEY_DOWNARROW;
        case Key::Ctrl:      return DKEY_FIRE;
        case Key::Space:     return DKEY_USE;
        case Key::Shift:
        case Key::RShift:    return DKEY_RSHIFT;
        case Key::Alt:       return DKEY_RALT;
        case Key::Tab:       return DKEY_TAB;
        case Key::Backspace: return DKEY_BACKSPACE;
        case Key::Minus:     return DKEY_MINUS;
        case Key::Equal:     return DKEY_EQUALS;
        case Key::F1:        return DKEY_F1;
        case Key::F2:        return DKEY_F2;
        case Key::F3:        return DKEY_F3;
        case Key::F4:        return DKEY_F4;
        case Key::F5:        return DKEY_F5;
        case Key::F6:        return DKEY_F6;
        case Key::F7:        return DKEY_F7;
        case Key::F8:        return DKEY_F8;
        case Key::F9:        return DKEY_F9;
        case Key::F10:       return DKEY_F10;
        case Key::F11:       return DKEY_F11;
        case Key::F12:       return DKEY_F12;
        case Key::Num0:      return 48;
        case Key::Num1:      return 49;
        case Key::Num2:      return 50;
        case Key::Num3:      return 51;
        case Key::Num4:      return 52;
        case Key::Num5:      return 53;
        case Key::Num6:      return 54;
        case Key::Num7:      return 55;
        case Key::Num8:      return 56;
        case Key::Num9:      return 57;
        case Key::A:         return 97;
        case Key::B:         return 98;
        case Key::C:         return 99;
        case Key::D:         return 100;
        case Key::E:         return 101;
        case Key::F:         return 102;
        case Key::G:         return 103;
        case Key::H:         return 104;
        case Key::I:         return 105;
        case Key::J:         return 106;
        case Key::K:         return 107;
        case Key::L:         return 108;
        case Key::M:         return 109;
        case Key::N:         return 110;
        case Key::O:         return 111;
        case Key::P:         return 112;
        case Key::Q:         return 113;
        case Key::R:         return 114;
        case Key::S:         return 115;
        case Key::T:         return 116;
        case Key::U:         return 117;
        case Key::V:         return 118;
        case Key::W:         return 119;
        case Key::X:         return 120;
        case Key::Y:         return 121;
        case Key::Z:         return 122;
        case Key::Comma:     return DKEY_STRAFE_L;
        case Key::Period:    return DKEY_STRAFE_R;
        default:             return 0;
    }
}

[module "DOOM Control Release"]
[description "While enabled, releases keyboard and mouse input back to Minecraft while keeping DOOM visible on screen."]
[category "Input"]
[icon "Scripting"]
class DoomControlReleaseModule {
    void onEnable() {
        g_doomControlReleased = true;
        G_ClearKeys();
        requestGameplayOverlay(false);
    }

    void onDisable() {
        g_doomControlReleased = false;
    }
}

[module "DOOM"]
[description "Play full DOOM inside Flarial V3 (pure AngelScript, DX11 & DX12)."]
[category "Utility"]
[icon "Scripting"]
class DoomModule {
    [section "Display"]
    [setting "Detail Mode"]
    [description "Software resolution or Hardware GPU 3D mode. GPU modes render 3D at native monitor resolution via VRAM meshes. WARNING: Software 640x400+ is very CPU-heavy!"]
    [options "High (320x200)", "Classic Low (160x200)", "Fast (160x100)", "Hi-Res 2x (640x400) [Heavy]", "Ultra 3x (960x600) [Very Heavy]", "Max 4x (1280x800) [Extreme]", "GPU 3D Fast (Flat)", "GPU 3D Texel-Grid (Baked)"]
    DoomDetailMode detailMode = DETAIL_HIGH;

    [setting "Size"] [min 0.5f] [max 6.0f] [step 0.1f]
    [description "Display scale of the DOOM window (resizable in HUD Editor; does not change internal resolution)."]
    float uiScale = 2.0f;

    [setting "Horizontal Offset"] [min -4096.0f] [max 4096.0f] [step 1.0f]
    [description "Left edge X in pixels (drag in HUD Editor to move)."]
    float horizontalOffset = 40.0f;

    [setting "Vertical Offset"] [min -4096.0f] [max 4096.0f] [step 1.0f]
    [description "Top edge Y in pixels (drag in HUD Editor to move)."]
    float verticalOffset = 40.0f;

    [setting "Screen Size"] [min 3] [max 11] [step 1]
    [description "DOOM viewport size (10 = full with status bar, 11 = fullscreen without status bar)."]
    int screenSize = 10;

    [setting "Gamma"] [min 0] [max 4] [step 1]
    [description "Brightness / gamma correction level (0-4)."]
    int gammaLevel = 0;

    [section "Controls"]
    [setting "Control Preset"]
    [description "Classic uses Arrow keys + Ctrl/Space. WASD adds W/A/S/D, Q/E turn, F use, and Mouse fire."]
    [options "Classic Arrows", "WASD + Mouse"]
    DoomControlPreset controlPreset = CONTROLS_CLASSIC;

    [setting "Capture Input"]
    [description "Block captured keys from reaching Minecraft. Enable 'DOOM Control Release' module or press the toggle key to return control to Minecraft."]
    bool captureInput = true;

    [setting "Toggle Capture Key"]
    [description "Quick keybind to toggle input capture without opening ClickGUI."]
    [keybind]
    string toggleCaptureKey = "";

    [setting "Always Run"]
    [description "Run at full speed without holding Shift."]
    bool alwaysRun = false;

    [section "Audio"]
    [setting "External Audio Helper"]
    [description "Emit SFX & Music events to script-store/doom-v3/doom_audio.json for doom_audio_helper."]
    bool enableAudioHelper = true;

    [setting "SFX Volume"] [min 0.0f] [max 1.0f] [step 0.05f]
    [description "Sound effects volume for doom_audio_helper."]
    float sfxVolume = 0.8f;

    [setting "Music Volume"] [min 0.0f] [max 1.0f] [step 0.05f]
    [description "Music volume for doom_audio_helper."]
    float musicVolume = 0.5f;

    [section "Debug"]
    [setting "Debug File Logging"]
    [description "Persist diagnostic logs to script-store/doom-v3/doom_log.json."]
    bool debugLogging = true;

    bool m_lastCaptureState = true;
    DoomDetailMode m_lastDetail = DETAIL_HIGH;
    int m_lastScreenSize = 10;
    int m_lastGamma = 0;

    void onEnable() {
        g_dlogEnabled = debugLogging;
        DLogInitSession();
        try {
            syncSettings();
            if (!g_doomInitialized) {
                DLogInfo("lifecycle", "Calling D_DoomInit()", true);
                if (!D_DoomInit()) {
                    DLogError("lifecycle", "D_DoomInit() returned false: " + g_doomFatalError);
                    return;
                }
                DLogInfo("lifecycle", "D_DoomInit() succeeded: lumps=" + formatInt(g_numlumps) +
                         " textures=" + formatUInt(g_textures.length()) +
                         " flats=" + formatInt(g_numflats) +
                         " sprites=" + formatInt(g_numspritelumps), true);
            } else {
                g_doomRunning = true;
                g_doomQuitRequested = false;
                g_doomNextTicTime = monotonicSeconds();
                g_blitForceRebuild = true;
                DLogInfo("lifecycle", "Resumed existing DOOM session", true);
            }
            if (captureInput && !g_doomControlReleased) {
                requestGameplayOverlay(true);
            }
        } catch {
            DLogError("onEnable", getExceptionInfo());
        }
    }

    void onDisable() {
        g_doomRunning = false;
        G_ClearKeys();
        requestGameplayOverlay(false);
        S_SetAudioSettings(enableAudioHelper, sfxVolume, musicVolume, true);
        S_FlushAudio();
        DLogInfo("lifecycle", "DOOM module disabled", true);
    }

    void syncSettings() {
        g_dlogEnabled = debugLogging;
        g_controlPreset = controlPreset;
        g_alwaysRun = alwaysRun;
        S_SetAudioSettings(enableAudioHelper, sfxVolume, musicVolume, g_paused || !g_doomRunning);

        if (detailMode != m_lastDetail) {
            m_lastDetail = detailMode;
            g_detailMode = detailMode;
            if (detailMode == DETAIL_HIRES_2X || detailMode == DETAIL_ULTRA_3X || detailMode == DETAIL_MAX_4X) {
                notify("DOOM Hi-Res Warning", "Internal resolution above 320x200 is CPU-heavy in AngelScript and may lower FPS.");
            }
            R_SetViewSize(g_screenblocks);
        }
        if (screenSize != m_lastScreenSize) {
            m_lastScreenSize = screenSize;
            g_screenblocks = screenSize;
            R_SetViewSize(g_screenblocks);
        }
        if (gammaLevel != m_lastGamma) {
            m_lastGamma = gammaLevel;
            V_UpdateGamma(gammaLevel);
        }
    }

    bool shouldCaptureInput() {
        return g_doomRunning && captureInput && !g_doomControlReleased && !flarialMenuOpen() && !hudEditing();
    }

    [onEvent]
    void onKey(KeyInputEvent@ event) {
        if (!g_doomRunning || flarialMenuOpen() || hudEditing()) return;

        if (!toggleCaptureKey.isEmpty() && event.down && event.matchesChord(toggleCaptureKey)) {
            captureInput = !captureInput;
            G_ClearKeys();
            requestGameplayOverlay(shouldCaptureInput());
            event.cancel = true;
            return;
        }

        if (g_doomControlReleased || !captureInput) return;

        int dkey = MapFlarialKeyToDoom(event.key);
        if (dkey != 0) {
            D_PostEvent(event.down ? EV_KEYDOWN : EV_KEYUP, dkey);
            event.cancel = true;
        }
    }

    [onEvent]
    void onMouse(MouseButtonEvent@ event) {
        if (!shouldCaptureInput()) return;
        if (controlPreset != CONTROLS_WASD) return;
        if (event.source != InputType::Mouse) return;

        if (event.button == MouseButton::Left) {
            D_PostEvent(event.down ? EV_KEYDOWN : EV_KEYUP, DKEY_FIRE);
            event.cancel = true;
        } else if (event.button == MouseButton::Right) {
            D_PostEvent(event.down ? EV_KEYDOWN : EV_KEYUP, DKEY_USE);
            event.cancel = true;
        }
    }

    [onEvent]
    void onKeyReset(KeyInputResetEvent@) {
        G_ClearKeys();
    }

    [onEvent]
    void onRender(RenderEvent@) {
        if (!g_doomInitialized || !g_doomRunning) return;

        try {
            if (g_doomQuitRequested) {
                g_doomQuitRequested = false;
                g_doomRunning = false;
                G_ClearKeys();
                requestGameplayOverlay(false);
                DLogInfo("lifecycle", "DOOM quit requested by user", true);
                notify("DOOM", "DOOM session ended. Re-enable the DOOM module to play again.");
                return;
            }

            syncSettings();

            bool capNow = shouldCaptureInput();
            if (capNow != m_lastCaptureState) {
                m_lastCaptureState = capNow;
                requestGameplayOverlay(capNow);
            }

            D_DoomStepFrame();
            S_FlushAudio();

            const Vec2 vp = viewportSize();
            if (vp.x <= 0.0f || vp.y <= 0.0f) return;

            float dispW = float(SCREENWIDTH) * uiScale;
            float dispH = float(SCREENHEIGHT) * uiScale;
            float pxW = dispW / float(g_fbW);
            float pxH = dispH / float(g_fbH);

            // Register movable/resizable bounding box with Flarial's HUD Editor
            uiPanel(
                uiRectCallback(this.drawHudBox),
                ScreenAttach::leftTop,
                UIConfig().absolutePosition(horizontalOffset, verticalOffset).sizingExact(dispW, dispH)
            );

            // Convert top-left HUD coordinates to bottom-left overUiTransaction coordinates
            float originX = horizontalOffset;
            float originY = vp.y - verticalOffset - dispH;

            bool useGpu3D = R_IsGpuMode() && g_gamestate == GS_LEVEL && !g_automapactive && !g_wiping && !g_menuactive && g_player.mo !is null;
            if (useGpu3D) {
                R_GpuPrepareFrame(vp.x, vp.y, originX, originY, dispW, dispH);

                // Emit GPU 3D chunks across overUiTransaction calls (max 2 static chunks per tx)
                int totalChunks = int(g_gpuStaticChunks.length());
                if (totalChunks == 0) {
                    g_gpuChunkStart = 0;
                    g_gpuChunkEnd = 0;
                    g_gpuIsFirstPass = true;
                    g_gpuIsLastPass = true;
                    overUiTransaction(renderTransactionCallback(this.drawDoomGpu3D));
                } else {
                    int c = 0;
                    while (c < totalChunks) {
                        int endC = c + 2;
                        if (endC > totalChunks) endC = totalChunks;
                        g_gpuChunkStart = c;
                        g_gpuChunkEnd = endC;
                        g_gpuIsFirstPass = (c == 0);
                        g_gpuIsLastPass = (endC >= totalChunks);
                        overUiTransaction(renderTransactionCallback(this.drawDoomGpu3D));
                        c = endC;
                    }
                }

                DLogHeartbeat(vp, 0);
                return;
            }

            V_PrepareBlit(originX, originY, pxW, pxH);

            uint totalInds = V_TotalIndicesCount();
            DLogHeartbeat(vp, totalInds);

            // Chunk bands dynamically across overUiTransaction calls so each callback
            // stays strictly under Flarial's 262,144 index / 64 draw budget.
            int b = 0;
            while (b < g_blitBands) {
                uint accInds = 0;
                uint accVerts = 0;
                int startB = b;
                int draws = 0;
                while (b < g_blitBands && draws < 60) {
                    uint bi = g_bandIndices[b].length();
                    uint bv = g_bandVerts[b].length();
                    if (draws > 0 && (accInds + bi > 250000 || accVerts + bv > 250000)) break;
                    accInds += bi;
                    accVerts += bv;
                    draws++;
                    b++;
                }
                g_blitBandStart = startB;
                g_blitBandEnd = b;
                overUiTransaction(renderTransactionCallback(this.drawDoomOverlay));
            }
        } catch {
            DLogError("onRender", getExceptionInfo());
        }
    }

    void drawHudBox(Rect@) {
        // Transparent anchor box tracked by Flarial's HUD Editor for drag & resize
    }

    bool g_gpuIsFirstPass = true;
    bool g_gpuIsLastPass = true;

    void drawDoomGpu3D(Transaction@ t) {
        R_GpuExecutePass(t, g_gpuIsFirstPass, g_gpuIsLastPass);
    }

    void drawDoomOverlay(Transaction@ t) {
        V_ExecuteBlitBandRange(t, g_blitBandStart, g_blitBandEnd);
    }
}
