import xml.etree.ElementTree as ET
import os
import subprocess
import gzip

def create_subtle_fnafie_cozy_song():
    # LMMS parameters: 48 ticks = 1 quarter beat, 192 ticks = 1 measure (4/4)
    # 32 measures = 6144 ticks
    # Tempo: 112 BPM (relaxed, cozy, jaunty stroll)
    
    sf2_path = "/home/a2548874e/Documentos/lmms/samples/soundfonts/SGM-V2.01.sf2"
    
    root = ET.Element("lmms-project", {
        "version": "1.0",
        "creator": "LMMS",
        "creatorversion": "1.2.2",
        "type": "song"
    })
    
    head = ET.SubElement(root, "head", {
        "timesig_numerator": "4",
        "timesig_denominator": "4",
        "bpm": "112",
        "mastervol": "90",
        "masterpitch": "0"
    })
    
    song = ET.SubElement(root, "song")
    tc = ET.SubElement(song, "trackcontainer")
    
    def add_sf2_track(name, patch, vol=90, pan=0, fxch=0, bank=0):
        t = ET.SubElement(tc, "track", {"type": "0", "name": name, "muted": "0", "solo": "0"})
        it = ET.SubElement(t, "instrumenttrack", {
            "usemasterpitch": "1", "pitchrange": "1", "pitch": "0", 
            "basenote": "57", "vol": str(vol), "pan": str(pan), "fxch": str(fxch)
        })
        inst = ET.SubElement(it, "instrument", {"name": "sf2player"})
        ET.SubElement(inst, "sf2player", {
            "src": sf2_path, "bank": str(bank), "patch": str(patch), "gain": "1.0",
            "reverbOn": "1", "reverbRoomSize": "0.35", "reverbLevel": "0.22", "reverbDamping": "0.4", "reverbWidth": "0.6"
        })
        return t

    def add_sample_track(name, sample_path, vol=95, pan=0, fxch=0):
        t = ET.SubElement(tc, "track", {"type": "0", "name": name, "muted": "0", "solo": "0"})
        it = ET.SubElement(t, "instrumenttrack", {
            "usemasterpitch": "1", "pitchrange": "1", "pitch": "0", 
            "basenote": "57", "vol": str(vol), "pan": str(pan), "fxch": str(fxch)
        })
        inst = ET.SubElement(it, "instrument", {"name": "audiofileprocessor"})
        ET.SubElement(inst, "audiofileprocessor", {
            "src": sample_path, "looped": "0", "reversed": "0", "start": "0", "end": "1"
        })
        return t

    def add_triple_osc_sub(name, vol=65, pan=0, fxch=2):
        t = ET.SubElement(tc, "track", {"type": "0", "name": name, "muted": "0", "solo": "0"})
        it = ET.SubElement(t, "instrumenttrack", {
            "usemasterpitch": "1", "pitchrange": "1", "pitch": "0", 
            "basenote": "57", "vol": str(vol), "pan": str(pan), "fxch": str(fxch)
        })
        inst = ET.SubElement(it, "instrument", {"name": "tripleoscillator"})
        ET.SubElement(inst, "tripleoscillator", {
            "osc1_vol": "100", "osc1_wave": "0", "osc1_pan": "0", "osc1_coarse": "0",
            "osc2_vol": "30", "osc2_wave": "0", "osc2_pan": "0", "osc2_coarse": "-12",
            "osc3_vol": "0", "osc3_wave": "0", "osc3_pan": "0", "osc3_coarse": "0"
        })
        return t

    # Tracks
    t_kick = add_sample_track("🥁 Soft Bouncy Kick", "/usr/share/lmms/samples/drums/kick_soft01.ogg", vol=88, pan=0, fxch=1)
    t_wood = add_sample_track("🪵 Goofy Woodblock & Rim", "/usr/share/lmms/samples/drums/wood01.ogg", vol=82, pan=15, fxch=1)
    t_shaker = add_sample_track("🌾 Shaker Groove", "/usr/share/lmms/samples/drums/shaker01.ogg", vol=68, pan=-20, fxch=1)
    t_clav = add_sample_track("🪘 Playful Claves & Accents", "/usr/share/lmms/samples/drums/clav01.ogg", vol=72, pan=25, fxch=1)
    t_tuba = add_sf2_track("🎺 Goofy Tuba (Oom-Pah)", patch=58, vol=92, pan=-5, fxch=2)
    t_pizz_bass = add_sf2_track("🎻 Pizzicato Upright Bass", patch=32, vol=85, pan=5, fxch=2)
    t_sub = add_triple_osc_sub("🫧 Warm Sub Cushion", vol=60, pan=0, fxch=2)
    t_uku = add_sf2_track("🪕 Ukulele / Nylon Comping", patch=24, vol=80, pan=-25, fxch=3)
    t_rhodes = add_sf2_track("🎹 Warm Rhodes Lounge Pad", patch=4, vol=76, pan=20, fxch=3)
    t_marimba = add_sf2_track("🪵 Wooden Marimba (Subtle Motif)", patch=12, vol=92, pan=-15, fxch=4)
    t_glock = add_sf2_track("✨ Toy Glockenspiel (Sparkles)", patch=9, vol=80, pan=30, fxch=4)
    t_whistle = add_sf2_track("🪈 Whimsical Whistle Lead", patch=78, vol=94, pan=10, fxch=5)
    t_flute = add_sf2_track("🌿 Cozy Recorder / Flute", patch=73, vol=86, pan=-10, fxch=5)
    t_pizz = add_sf2_track("🎻 Bouncy Pizzicato Strings", patch=45, vol=82, pan=25, fxch=6)
    t_accord = add_sf2_track("🪗 Tomodachi Accordion Fills", patch=21, vol=80, pan=-20, fxch=7)

    def add_notes(track, pattern_name, notes_list, total_len=6144):
        pat = ET.SubElement(track, "pattern", {
            "name": pattern_name, "pos": "0", "len": str(total_len),
            "steps": "256", "type": "1", "muted": "0"
        })
        for n in notes_list:
            p = ET.SubElement(pat, "note", {
                "pos": str(n[0]), "len": str(n[1]), "key": str(n[2]),
                "vol": str(n[3]), "pan": str(n[4] if len(n) > 4 else 0)
            })

    # ========================================================
    # 1. PERCUSSION (Clean, steady, relaxed animal crossing bounce)
    # ========================================================
    kick_notes = []
    wood_notes = []
    shaker_notes = []
    clav_notes = []

    for bar in range(32):
        bpos = bar * 192
        # Kick on beat 1 and 3 (0 and 96)
        kick_notes.append((bpos + 0, 32, 57, 92))
        kick_notes.append((bpos + 96, 32, 57, 88))
        if bar % 2 == 1 and bar not in (7, 15, 23, 31):
            # light cozy skip
            kick_notes.append((bpos + 168, 16, 57, 70))

        # Woodblock on beat 2 and 4 (48 and 144)
        wood_notes.append((bpos + 48, 20, 57, 88))
        if bar in (3, 7, 11, 15, 19, 23, 27, 31):
            # cheerful little roll
            wood_notes.append((bpos + 144, 12, 57, 82))
            wood_notes.append((bpos + 156, 12, 57, 88))
            wood_notes.append((bpos + 168, 12, 57, 94))
            wood_notes.append((bpos + 180, 12, 57, 100))
        else:
            wood_notes.append((bpos + 144, 20, 57, 86))

        # Shaker in steady 16ths with relaxed swing dynamics
        for step in range(16):
            spos = bpos + step * 12
            svel = 80 if step % 4 == 0 else (68 if step % 4 == 2 else 50)
            shaker_notes.append((spos, 10, 57, svel))

        # Claves & accents
        if bar % 2 == 0:
            clav_notes.append((bpos + 24, 14, 57, 75))
            clav_notes.append((bpos + 120, 14, 57, 80))
        else:
            clav_notes.append((bpos + 72, 14, 57, 78))

    add_notes(t_kick, "Kick Track", kick_notes)
    add_notes(t_wood, "Woodblock Track", wood_notes)
    add_notes(t_shaker, "Shaker Track", shaker_notes)
    add_notes(t_clav, "Claves Track", clav_notes)

    # ========================================================
    # 2. HARMONY & BASS PROGRESSION
    # Bm7 -> Gmaj7 -> Em7 -> F#7 (Section A)
    # Gmaj7 -> A7 -> F#m7 -> Bm7 -> Em7 -> A7 -> Dmaj7 -> F#7 (Section B)
    # ========================================================
    # Bass mapping: (root, 5th, octave)
    # Bm: 35(B1), 42(F#2), 47(B2)
    # G:  31(G1), 38(D2), 43(G2)
    # Em: 28(E1), 35(B1), 40(E2)
    # F#: 30(F#1), 37(C#2), 42(F#2)
    # A:  33(A1), 40(E2), 45(A2)
    # D:  38(D2), 33(A1), 50(D3)
    # F#m: 30(F#1), 37(C#2), 42(F#2)

    bass_data = [
        # 0-7 (Section A)
        ("Bm", 35, 42, 47), ("G", 31, 38, 43), ("Em", 28, 35, 40), ("F#", 30, 37, 42),
        ("Bm", 35, 42, 47), ("G", 31, 38, 43), ("Em", 28, 35, 40), ("F#", 30, 37, 42),
        # 8-15 (Section B)
        ("G", 31, 38, 43), ("A", 33, 40, 45), ("F#m", 30, 37, 42), ("Bm", 35, 42, 47),
        ("Em", 28, 35, 40), ("A", 33, 40, 45), ("D", 38, 33, 50), ("F#", 30, 37, 42),
        # 16-23 (Section A')
        ("Bm", 35, 42, 47), ("G", 31, 38, 43), ("Em", 28, 35, 40), ("F#", 30, 37, 42),
        ("Bm", 35, 42, 47), ("G", 31, 38, 43), ("Em", 28, 35, 40), ("F#", 30, 37, 42),
        # 24-31 (Section B' + Outro)
        ("G", 31, 38, 43), ("A", 33, 40, 45), ("F#m", 30, 37, 42), ("Bm", 35, 42, 47),
        ("Em", 28, 35, 40), ("A", 33, 40, 45), ("D", 38, 33, 50), ("Turn", 37, 30, 35)
    ]

    tuba_notes = []
    pizz_bass_notes = []
    sub_notes = []

    for bar, ch in enumerate(bass_data):
        bpos = bar * 192
        r, f, octv = ch[1], ch[2], ch[3]
        if ch[0] != "Turn":
            # Tuba oom-pah: root on 1 (0), fifth on 3 (96)
            tuba_notes.append((bpos + 0, 36, r, 102))
            tuba_notes.append((bpos + 48, 18, r + 12, 80)) # cute bouncy octave blip
            tuba_notes.append((bpos + 96, 36, f, 98))
            tuba_notes.append((bpos + 144, 20, f + 1, 85)) # walking touch

            # Pizz bass
            pizz_bass_notes.append((bpos + 0, 24, r + 12, 92))
            pizz_bass_notes.append((bpos + 48, 24, r + 12, 78))
            pizz_bass_notes.append((bpos + 96, 24, f + 12, 92))
            pizz_bass_notes.append((bpos + 144, 24, octv, 85))

            # Sub cushion
            sub_notes.append((bpos + 0, 80, r, 85))
            sub_notes.append((bpos + 96, 80, f if f < 36 else f - 12, 80))
        else:
            # Turnaround in bar 31 smoothly leading back to Bm
            tuba_notes.append((bpos + 0, 32, 37, 100)) # C#
            tuba_notes.append((bpos + 48, 24, 30, 95))  # F#
            tuba_notes.append((bpos + 96, 24, 33, 98))  # A
            tuba_notes.append((bpos + 144, 24, 34, 105)) # A# -> resolves to B

            pizz_bass_notes.append((bpos + 0, 24, 49, 92))
            pizz_bass_notes.append((bpos + 48, 24, 42, 90))
            pizz_bass_notes.append((bpos + 96, 24, 45, 95))
            pizz_bass_notes.append((bpos + 144, 24, 46, 105))

            sub_notes.append((bpos + 0, 80, 37, 85))
            sub_notes.append((bpos + 96, 80, 30, 90))

    add_notes(t_tuba, "Tuba Track", tuba_notes)
    add_notes(t_pizz_bass, "Pizz Bass Track", pizz_bass_notes)
    add_notes(t_sub, "Sub Bass Track", sub_notes)

    # 3. CHORDS (Ukulele & Rhodes)
    chord_map = {
        "Bm":  [59, 62, 66, 69], # Bm7
        "G":   [55, 59, 62, 66], # Gmaj7
        "Em":  [55, 59, 62, 64], # Em7
        "F#":  [54, 58, 61, 64], # F#7
        "A":   [57, 61, 64, 67], # A7
        "D":   [57, 62, 66, 69], # Dmaj7
        "F#m": [54, 57, 61, 64], # F#m7
        "Turn":[58, 61, 64, 67]  # F#7 / C#dim
    }

    uku_notes = []
    rhodes_notes = []

    for bar, ch in enumerate(bass_data):
        bpos = bar * 192
        c_notes = chord_map[ch[0]]
        # Rhodes: soft warm pad
        for k in c_notes:
            rhodes_notes.append((bpos + 0, 180, k, 72))

        # Ukulele: offbeats on & of 1, 2, 3, 4 (24, 72, 120, 168)
        for off in [24, 72, 120, 168]:
            v = 82 if off in (72, 168) else 74
            for idx, k in enumerate(c_notes):
                uku_notes.append((bpos + off + idx * 2, 18, k + 12, v))

    add_notes(t_rhodes, "Rhodes Chords Track", rhodes_notes)
    add_notes(t_uku, "Ukulele Track", uku_notes)

    # ========================================================
    # 4. SUBTLE & MUSICAL ADAPTATION OF THE FNAFIE MOTIF
    # Motif Core Hook:
    # Phrase A: B ... A - B ...
    # Phrase B: F# - B - A - F# - B - F# - D ...
    #
    # Now cleanly QUANTIZED into the 4/4 relaxed groove:
    # Measure 1:
    # Beat 1 (0): B4 (len 36)
    # Beat 2& (72): A4 (len 24)
    # Beat 3 (96): B4 (len 36)
    # Beat 4: gentle breath/woodblock tap
    #
    # Measure 2:
    # Beat 1 (0): F#4 (len 20)
    # Beat 1& (24): B4 (len 20)
    # Beat 2 (48): A4 (len 20)
    # Beat 2& (72): F#4 (len 20)
    # Beat 3 (96): B4 (len 20)
    # Beat 3& (120): F#4 (len 20)
    # Beat 4 (144): D4 (len 44, warm resolution!)
    # ========================================================

    whistle_notes = []
    marimba_notes = []
    glock_notes = []
    flute_notes = []
    pizz_notes = []
    accord_notes = []

    def add_subtle_motif(start_bar, lead_list, double_list, oct_shift=0):
        bpos = start_bar * 192
        # Bar 1 of motif: B4 ... A4 - B4
        lead_list.append((bpos + 0, 36, 71 + oct_shift, 98))
        lead_list.append((bpos + 72, 22, 69 + oct_shift, 95))
        lead_list.append((bpos + 96, 40, 71 + oct_shift, 102))

        double_list.append((bpos + 0, 36, 59 + oct_shift, 82))
        double_list.append((bpos + 72, 22, 57 + oct_shift, 80))
        double_list.append((bpos + 96, 40, 59 + oct_shift, 85))

        # Bar 2 of motif: F#4 - B4 - A4 - F#4 - B4 - F#4 - D4
        bpos2 = bpos + 192
        m2_notes = [
            (0, 20, 66),   # F#4
            (24, 20, 71),  # B4
            (48, 20, 69),  # A4
            (72, 20, 66),  # F#4
            (96, 20, 71),  # B4
            (120, 20, 66), # F#4
            (144, 44, 62)  # D4
        ]
        for mn in m2_notes:
            lead_list.append((bpos2 + mn[0], mn[1], mn[2] + oct_shift, 96))
            double_list.append((bpos2 + mn[0], mn[1], mn[2] + oct_shift - 12 if oct_shift >= 12 else mn[2] + oct_shift, 78))

    # SECTION A (Bars 0-7):
    # Bars 0-1: Subtle Motif by Whistle with Marimba acoustic touch
    add_subtle_motif(0, whistle_notes, marimba_notes, oct_shift=0)

    # Bars 2-3: Playful answer / variation
    # B ... A - B ... then cute scale: C# - D - E - F# - D
    bpos2 = 2 * 192
    whistle_notes.extend([
        (bpos2 + 0, 36, 71, 98),
        (bpos2 + 72, 22, 69, 95),
        (bpos2 + 96, 40, 71, 102),
        (bpos2 + 192 + 0, 24, 73, 95),   # C#5
        (bpos2 + 192 + 24, 24, 74, 98),  # D5
        (bpos2 + 192 + 48, 24, 76, 100), # E5
        (bpos2 + 192 + 72, 36, 78, 105), # F#5
        (bpos2 + 192 + 120, 48, 74, 95)  # D5
    ])
    pizz_notes.extend([
        (bpos2 + 192 + 0, 18, 66, 85),
        (bpos2 + 192 + 48, 18, 69, 85),
        (bpos2 + 192 + 96, 18, 71, 90),
        (bpos2 + 192 + 144, 24, 74, 95)
    ])

    # Bars 4-5: Subtle Motif again, this time Marimba leads with Flute answering!
    add_subtle_motif(4, marimba_notes, flute_notes, oct_shift=0)
    glock_notes.extend([
        (4 * 192 + 0, 24, 83, 80), (4 * 192 + 96, 24, 83, 85),
        (5 * 192 + 144, 36, 74, 90)
    ])

    # Bars 6-7: Em7 -> F#7 charming comedic cadence
    bpos6 = 6 * 192
    whistle_notes.extend([
        (bpos6 + 0, 36, 76, 95), (bpos6 + 48, 24, 78, 98), (bpos6 + 72, 24, 79, 102),
        (bpos6 + 120, 36, 83, 105), (bpos6 + 156, 30, 81, 95),
        (bpos6 + 192 + 0, 24, 78, 102), (bpos6 + 192 + 36, 20, 76, 95), (bpos6 + 192 + 72, 24, 74, 98),
        (bpos6 + 192 + 108, 24, 73, 95), (bpos6 + 192 + 144, 36, 70, 100)
    ])
    accord_notes.extend([
        (bpos6 + 192 + 96, 80, 58, 80), (bpos6 + 192 + 96, 80, 64, 80), (bpos6 + 192 + 96, 80, 70, 80)
    ])

    # ========================================================
    # SECTION B (Bars 8-15):
    # Pure Tomodachi Life / Animal Crossing Quirky B-theme!
    # Sunny, heartwarming, bouncy contrast!
    # ========================================================
    for bar_idx in range(8):
        bar_b = 8 + bar_idx
        bpos = bar_b * 192

        if bar_idx == 0: # Bar 8 (Gmaj7): "Doo-doo-doo, doo-da-doo"
            whistle_notes.extend([
                (bpos + 0, 36, 79, 98), (bpos + 48, 24, 81, 95), (bpos + 72, 24, 83, 102),
                (bpos + 120, 36, 81, 95), (bpos + 156, 30, 79, 90)
            ])
            glock_notes.extend([(bpos + 0, 24, 91, 80), (bpos + 48, 24, 93, 80), (bpos + 96, 24, 95, 85)])
        elif bar_idx == 1: # Bar 9 (A7)
            whistle_notes.extend([
                (bpos + 0, 36, 81, 100), (bpos + 48, 24, 83, 98), (bpos + 72, 24, 85, 105),
                (bpos + 120, 48, 83, 98)
            ])
            pizz_notes.extend([(bpos + 48, 18, 69, 85), (bpos + 96, 18, 73, 90), (bpos + 144, 18, 76, 95)])
        elif bar_idx == 2: # Bar 10 (F#m7)
            flute_notes.extend([
                (bpos + 0, 36, 81, 95), (bpos + 48, 24, 78, 92), (bpos + 96, 36, 76, 90), (bpos + 144, 40, 73, 88)
            ])
            marimba_notes.extend([(bpos + 24, 20, 69, 82), (bpos + 72, 20, 66, 82), (bpos + 120, 20, 64, 82)])
        elif bar_idx == 3: # Bar 11 (Bm7): Subtle motif echo (B ... A - B)
            marimba_notes.extend([
                (bpos + 0, 36, 71, 98), (bpos + 72, 22, 69, 92), (bpos + 96, 40, 71, 100)
            ])
            whistle_notes.extend([(bpos + 120, 24, 81, 90), (bpos + 144, 40, 83, 95)])
        elif bar_idx == 4: # Bar 12 (Em7)
            whistle_notes.extend([
                (bpos + 0, 36, 76, 95), (bpos + 48, 24, 78, 92), (bpos + 72, 24, 79, 98),
                (bpos + 120, 36, 83, 102), (bpos + 156, 30, 81, 95)
            ])
            accord_notes.extend([(bpos + 0, 80, 64, 75), (bpos + 96, 80, 67, 75)])
        elif bar_idx == 5: # Bar 13 (A7)
            whistle_notes.extend([
                (bpos + 0, 36, 81, 98), (bpos + 48, 36, 78, 95), (bpos + 96, 36, 76, 92), (bpos + 144, 36, 73, 90)
            ])
            pizz_notes.extend([(bpos + 0, 20, 69, 85), (bpos + 48, 20, 67, 85), (bpos + 96, 20, 64, 85)])
        elif bar_idx == 6: # Bar 14 (Dmaj7)
            flute_notes.extend([
                (bpos + 0, 48, 74, 100), (bpos + 48, 36, 78, 95), (bpos + 96, 48, 81, 100), (bpos + 144, 36, 85, 105)
            ])
            glock_notes.extend([(bpos + 0, 24, 86, 80), (bpos + 96, 24, 93, 80)])
        elif bar_idx == 7: # Bar 15 (F#7 Turnaround)
            marimba_notes.extend([
                (bpos + 0, 20, 73, 95), (bpos + 24, 20, 76, 95), (bpos + 48, 20, 79, 100), (bpos + 72, 20, 78, 95),
                (bpos + 96, 24, 74, 98), (bpos + 120, 24, 73, 95), (bpos + 144, 24, 70, 95), (bpos + 168, 24, 66, 105)
            ])
            accord_notes.extend([(bpos + 96, 90, 58, 80), (bpos + 96, 90, 64, 80), (bpos + 96, 90, 70, 80)])

    # ========================================================
    # SECTION A' (Bars 16-23):
    # Full celebratory return of the subtle motif!
    # Whistle + Glockenspiel octaves + Marimba running arpeggios
    # ========================================================
    add_subtle_motif(16, whistle_notes, glock_notes, oct_shift=12)
    for bar_a in range(4):
        bpos = (16 + bar_a) * 192
        if bar_a in (0, 1): # Bm
            m_notes = [59, 62, 66, 71, 74, 71, 66, 62]
        elif bar_a == 2: # G
            m_notes = [55, 59, 62, 67, 71, 67, 62, 59]
        elif bar_a == 3: # F#
            m_notes = [54, 58, 61, 66, 70, 66, 61, 58]
        for step_idx, mn in enumerate(m_notes):
            marimba_notes.append((bpos + step_idx * 24, 18, mn, 75 + (step_idx % 2) * 8))

    # Bars 20-23: Big Grand Goofy finish of Section A'
    bpos20 = 20 * 192
    whistle_notes.extend([
        (bpos20 + 0, 36, 83, 102), (bpos20 + 48, 24, 86, 105), (bpos20 + 96, 36, 90, 110), (bpos20 + 144, 40, 93, 112)
    ])
    glock_notes.extend([
        (bpos20 + 0, 24, 95, 85), (bpos20 + 48, 24, 98, 88), (bpos20 + 96, 24, 102, 90), (bpos20 + 144, 24, 105, 95)
    ])
    flute_notes.extend([
        (bpos20 + 192 + 0, 36, 90, 102), (bpos20 + 192 + 48, 36, 88, 98), (bpos20 + 192 + 96, 36, 86, 95), (bpos20 + 192 + 144, 40, 83, 90)
    ])
    pizz_notes.extend([
        (bpos20 + 384 + 0, 24, 76, 92), (bpos20 + 384 + 48, 24, 79, 95), (bpos20 + 384 + 96, 24, 81, 98), (bpos20 + 384 + 144, 24, 85, 102),
        (bpos20 + 576 + 0, 24, 86, 102), (bpos20 + 576 + 48, 24, 85, 98), (bpos20 + 576 + 96, 24, 81, 95), (bpos20 + 576 + 144, 36, 78, 98)
    ])

    # ========================================================
    # SECTION B' + OUTRO LOOP TURNAROUND (Bars 24-31):
    # ========================================================
    for bar_idx in range(8):
        bar_b = 24 + bar_idx
        bpos = bar_b * 192

        if bar_idx == 0:
            whistle_notes.extend([
                (bpos + 0, 36, 79, 98), (bpos + 48, 24, 81, 95), (bpos + 72, 24, 83, 102),
                (bpos + 120, 36, 81, 95), (bpos + 156, 30, 79, 90)
            ])
            marimba_notes.extend([(bpos + 0, 20, 67, 82), (bpos + 48, 20, 71, 82), (bpos + 96, 20, 74, 82)])
        elif bar_idx == 1:
            whistle_notes.extend([
                (bpos + 0, 36, 81, 100), (bpos + 48, 24, 83, 98), (bpos + 72, 24, 85, 105),
                (bpos + 120, 48, 83, 98)
            ])
            flute_notes.extend([(bpos + 48, 36, 73, 90), (bpos + 120, 36, 76, 92)])
        elif bar_idx == 2:
            flute_notes.extend([
                (bpos + 0, 36, 81, 95), (bpos + 48, 24, 78, 92), (bpos + 96, 36, 76, 90), (bpos + 144, 40, 73, 88)
            ])
            glock_notes.extend([(bpos + 0, 24, 93, 80), (bpos + 96, 24, 88, 80)])
        elif bar_idx == 3: # Motif echo: B ... A - B
            marimba_notes.extend([
                (bpos + 0, 36, 71, 98), (bpos + 72, 22, 69, 95), (bpos + 96, 40, 71, 102)
            ])
            whistle_notes.extend([(bpos + 120, 24, 81, 92), (bpos + 144, 40, 83, 98)])
        elif bar_idx == 4:
            whistle_notes.extend([
                (bpos + 0, 36, 76, 95), (bpos + 48, 24, 78, 92), (bpos + 72, 24, 79, 98),
                (bpos + 120, 36, 83, 102), (bpos + 156, 30, 81, 95)
            ])
        elif bar_idx == 5:
            whistle_notes.extend([
                (bpos + 0, 36, 81, 98), (bpos + 48, 36, 78, 95), (bpos + 96, 36, 76, 92), (bpos + 144, 36, 73, 90)
            ])
        elif bar_idx == 6:
            flute_notes.extend([
                (bpos + 0, 48, 74, 100), (bpos + 48, 36, 78, 95), (bpos + 96, 48, 81, 100), (bpos + 144, 36, 83, 105)
            ])
            glock_notes.extend([(bpos + 0, 24, 86, 80), (bpos + 96, 24, 93, 80)])
        elif bar_idx == 7: # Turnaround connecting smoothly to bar 0!
            marimba_notes.extend([
                (bpos + 0, 20, 66, 92), (bpos + 24, 20, 68, 92), (bpos + 48, 20, 70, 95), (bpos + 72, 20, 71, 98),
                (bpos + 96, 20, 73, 100), (bpos + 120, 20, 75, 102), (bpos + 144, 20, 77, 105), (bpos + 168, 20, 70, 108)
            ])
            whistle_notes.extend([
                (bpos + 96, 24, 74, 92), (bpos + 120, 24, 73, 92), (bpos + 144, 24, 70, 98), (bpos + 168, 20, 69, 102)
            ])
            glock_notes.extend([(bpos + 144, 20, 94, 85), (bpos + 168, 20, 95, 90)])
            accord_notes.extend([(bpos + 96, 90, 58, 80), (bpos + 96, 90, 64, 80), (bpos + 96, 90, 70, 80)])

    add_notes(t_marimba, "Marimba Motif Track", marimba_notes)
    add_notes(t_glock, "Glockenspiel Track", glock_notes)
    add_notes(t_whistle, "Whistle Lead Track", whistle_notes)
    add_notes(t_flute, "Flute & Recorder Track", flute_notes)
    add_notes(t_pizz, "Pizzicato Strings Track", pizz_notes)
    add_notes(t_accord, "Accordion Fills Track", accord_notes)

    # FX MIXER
    fx = ET.SubElement(song, "fxmixer", {
        "width": "600", "height": "350", "x": "5", "y": "310",
        "visible": "0", "minimized": "0", "maximized": "0"
    })
    ET.SubElement(fx, "fxchannel", {"num": "0", "name": "Master", "volume": "0.85", "muted": "0", "solo": "0"})
    
    ch1 = ET.SubElement(fx, "fxchannel", {"num": "1", "name": "Cozy Drums & Perc", "volume": "0.80", "muted": "0", "solo": "0"})
    ET.SubElement(ch1, "send", {"channel": "0", "amount": "1"})

    ch2 = ET.SubElement(fx, "fxchannel", {"num": "2", "name": "Tuba & Bouncy Bass", "volume": "0.78", "muted": "0", "solo": "0"})
    ET.SubElement(ch2, "send", {"channel": "0", "amount": "1"})

    ch3 = ET.SubElement(fx, "fxchannel", {"num": "3", "name": "Ukulele & Rhodes Chords", "volume": "0.78", "muted": "0", "solo": "0"})
    ET.SubElement(ch3, "send", {"channel": "0", "amount": "1"})

    ch4 = ET.SubElement(fx, "fxchannel", {"num": "4", "name": "Marimba Subtle Motif", "volume": "0.82", "muted": "0", "solo": "0"})
    ET.SubElement(ch4, "send", {"channel": "0", "amount": "1"})

    ch5 = ET.SubElement(fx, "fxchannel", {"num": "5", "name": "Whimsical Whistle & Flute", "volume": "0.84", "muted": "0", "solo": "0"})
    ET.SubElement(ch5, "send", {"channel": "0", "amount": "1"})

    ch6 = ET.SubElement(fx, "fxchannel", {"num": "6", "name": "Bouncy Pizz Strings", "volume": "0.78", "muted": "0", "solo": "0"})
    ET.SubElement(ch6, "send", {"channel": "0", "amount": "1"})

    ch7 = ET.SubElement(fx, "fxchannel", {"num": "7", "name": "Tomodachi Accordion", "volume": "0.76", "muted": "0", "solo": "0"})
    ET.SubElement(ch7, "send", {"channel": "0", "amount": "1"})

    ET.SubElement(song, "ControllerRackView")
    ET.SubElement(song, "pianoroll")
    ET.SubElement(song, "automationeditor")
    ET.SubElement(song, "projectnotes")
    ET.SubElement(song, "timeline")
    ET.SubElement(song, "controllers")

    xml_str = ET.tostring(root, encoding="utf-8", xml_declaration=True)
    return xml_str

if __name__ == "__main__":
    xml_data = create_subtle_fnafie_cozy_song()
    
    os.makedirs("/home/a2548874e/Circuiteate 2/assets/music", exist_ok=True)
    os.makedirs("/home/a2548874e/Documentos/lmms/projects", exist_ok=True)

    dest_mmp_circ = "/home/a2548874e/Circuiteate 2/assets/music/fnafie_cozy_goofy.mmp"
    dest_mmpz_circ = "/home/a2548874e/Circuiteate 2/assets/music/fnafie_cozy_goofy.mmpz"
    dest_mmp_doc = "/home/a2548874e/Documentos/lmms/projects/fnafie_cozy_goofy.mmp"
    dest_mmpz_doc = "/home/a2548874e/Documentos/lmms/projects/fnafie_cozy_goofy.mmpz"

    with open(dest_mmp_circ, "wb") as f:
        f.write(xml_data)
    with open(dest_mmp_doc, "wb") as f:
        f.write(xml_data)

    with gzip.open(dest_mmpz_circ, "wb") as f:
        f.write(xml_data)
    with gzip.open(dest_mmpz_doc, "wb") as f:
        f.write(xml_data)

    print("Subtle cozy FNAFIE song generated successfully!")
