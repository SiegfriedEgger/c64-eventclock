; C64 UHR in Maschinensprache, Stufe 2
; Ablauf: ZEIT? (hhmm) -> LAUFSCHRIFT? (J/N) -> bis zu 10 Texte -> endloser Lauf
; Uhr: grosse Ziffern (6x10 Zeichen, 2x2 Bloecke je Bildpunkt)
; Laufschrift: eigener Zeichensatz, jeder Buchstabe 2x2 Zeichen gross
; Zeitbasis: Echtzeituhr (TOD) der CIA 1, getaktet aus der Netzfrequenz.
; Beim Start wird gemessen, ob der TOD-Takt 50 oder 60 Hz hat, und der Teiler
; passend gesetzt. Damit laeuft die Uhr auf PAL- und NTSC-Geraeten richtig.
; Kommt kein TOD-Takt (Netzteil ohne 9 V Wechselspannung, defekte CIA), zaehlt
; die Uhr ersatzweise mit der Jiffy-Uhr des Kernals (60 Hz aus CIA-Timer).

.setcpu "6502"

SCREEN  = $0400
COLRAM  = $D800
GETIN   = $FFE4
JIFFY   = $A2           ; niederwertiges Byte der Jiffy-Uhr (60 Hz)
TOD10   = $DC08         ; CIA 1: Zehntelsekunden der Echtzeituhr
TODSEC  = $DC09
TODMIN  = $DC0A
TODHR   = $DC0B
CIA1CRA = $DC0E         ; Bit 7: 1 = TOD-Takt 50 Hz, 0 = 60 Hz
CIA1CRB = $DC0F         ; Bit 7: 0 = Schreiben stellt die Uhr (nicht den Alarm)
CIA2TAL = $DD04         ; CIA 2: Timer A und B als Stoppuhr fuer die Messung
CIA2TAH = $DD05
CIA2TBL = $DD06
CIA2TBH = $DD07
CIA2ICR = $DD0D
CIA2CRA = $DD0E
CIA2CRB = $DD0F
CHARSET = $3000         ; eigener Zeichensatz (VIC-Bank 0)
TEXTBUF = $3800         ; Laufschrift-Puffer (Bildschirmcodes, 0 = Luecke)
TEXTMAX = 30            ; Zeichen je Text
NTEXT   = 10            ; hoechstens 10 Texte
WTOP    = $06F8         ; Zeile 19
WBOT    = $0720         ; Zeile 20

.segment "ZEROPAGE"
gptr:   .res 2
rp:     .res 2
sp:     .res 2          ; Fensterzeiger Laufschrift
bp:     .res 2          ; Schreibzeiger Puffer

.segment "BSS"
hh:       .res 1
mm:       .res 1
ss:       .res 1          ; Sekunden 0..59
tenth:    .res 1          ; Zehntelsekunden 0..9
lastt:    .res 1          ; letzter gelesener Stand der Taktquelle
jacc:     .res 1          ; Jiffy-Rest (6 Jiffys = 1 Zehntel)
newsec:   .res 1          ; 1 = Sekunde hat gewechselt
newmin:   .res 1          ; 1 = Minute hat gewechselt
todmode:  .res 1          ; 0 = Jiffy-Uhr, 1 = TOD 50 Hz, 2 = TOD 60 Hz
ntsc:     .res 1          ; 0 = PAL, 1 = NTSC
stepf:    .res 1          ; Bilder je Laufschrift-Schritt
nlo:      .res 1          ; Messwert TOD-Takt (Einheit 256 Systemtakte)
nhi:      .res 1
colon_on: .res 1
wtick:    .res 1
shift:    .res 1
dsel:     .res 1
xcol:     .res 1
rowidx:   .res 1
bits:     .res 1
mask:     .res 1
tmp:      .res 1
ones:     .res 1
digs:     .res 4
idx:      .res 1
scroll_on: .res 1
ntext:    .res 1
tlen:     .res 1
endp:     .res 2          ; letzte Fensterposition
gapv:     .res 1
gapn:     .res 1
gapg:     .res 1          ; Luecke zwischen Texten in Schritten
wsave:    .res 1
scnt:     .res 1
gbuf:     .res 8
key:      .res 1          ; Font-Code des Zeichens (Puffer)
ech:      .res 1          ; Bildschirmcode fuer die Anzeige bei der Eingabe

.segment "CODE"

start:
        lda #0
        sta $D020
        sta $D021
        lda #$17                ; Kleinschrift-Zeichensatz (ROM) fuer Eingabe
        sta $D018
        lda #32
        jsr clear_screen
        jsr build_charset       ; jetzt schon: nach der Zeiteingabe keine Interruptsperre mehr
        jsr detect_video
        jsr tod_init
        jsr show_base

        lda #<s_time
        sta gptr
        lda #>s_time
        sta gptr+1
        lda #<SCREEN
        sta rp
        lda #>SCREEN
        sta rp+1
        jsr puts
        ; vier Ziffern einlesen (Index im Speicher, GETIN veraendert X)
        lda #0
        sta idx
getk:
        jsr GETIN
        cmp #0
        beq getk
        cmp #$30
        bcc getk
        cmp #$3A
        bcs getk
        sec
        sbc #$30
        ldx idx
        sta digs,x
        clc
        adc #$30
        sta SCREEN+25,x
        inc idx
        lda idx
        cmp #4
        bne getk

        ; hh = digs0*10 + digs1
        lda digs
        asl a
        sta tmp
        asl a
        asl a
        clc
        adc tmp
        clc
        adc digs+1
        cmp #24
        bcc hh_ok
        lda #0
hh_ok:
        sta hh

        ; mm = digs2*10 + digs3
        lda digs+2
        asl a
        sta tmp
        asl a
        asl a
        clc
        adc tmp
        clc
        adc digs+3
        cmp #60
        bcc mm_ok
        lda #0
mm_ok:
        sta mm
        jsr clock_start         ; ab jetzt laeuft die Zeit, auch waehrend der Texteingabe

        ; Laufschrift ja/nein
        lda #<s_lauf
        sta gptr
        lda #>s_lauf
        sta gptr+1
        lda #<(SCREEN+80)
        sta rp
        lda #>(SCREEN+80)
        sta rp+1
        jsr ask_yn
        sta scroll_on
        beq no_text
        jsr text_input          ; setzt scroll_on=0, wenn kein Text kommt
no_text:

        lda #$1C                ; Zeichensatz bei $3000, Bildschirm bei $0400
        sta $D018
        lda #0
        jsr clear_screen

        lda #0
        sta wtick
        sta shift
        jsr apply_shift
        jsr timekeep
        lda #0
        sta newsec
        sta newmin
        jsr set_colon
        jsr draw_all
        lda scroll_on
        beq mainloop
        lda #<TEXTBUF
        sta sp
        lda #>TEXTBUF
        sta sp+1
        jsr scroll_draw

mainloop:
        jsr wait_frame
        jsr timekeep
        lda newsec
        beq no_sec
        lda #0
        sta newsec
        jsr set_colon           ; Doppelpunkt: gerade Sekunde an, ungerade aus
        jsr draw_colon
no_sec:
        inc wtick
        lda wtick
        cmp stepf
        bcc no_worker
        lda #0
        sta wtick
        lda scroll_on
        beq no_worker
        jsr scroll_step
no_worker:
        lda newmin
        beq mainloop
        lda #0
        sta newmin
        jsr shift_step
        jsr draw_all
        jmp mainloop

; ---------------------------------------------------------------
; Zeitbasis
; ---------------------------------------------------------------

; PAL oder NTSC: letzte Rasterzeile vor dem Ruecksprung auf Zeile 0.
; PAL 311 ($37), NTSC 262 oder 261 ($06, $05). Bestimmt nur das Tempo der Laufschrift.
detect_video:
        sei
dv1:    lda $D012
dv2:    cmp $D012
        beq dv2
        bmi dv1
        cli
        ldx #0
        ldy #12                 ; PAL: 12 Bilder = 0,24 s je Schritt
        cmp #$20
        bcs dv3
        inx
        ldy #14                 ; NTSC: 14 Bilder = 0,23 s je Schritt
dv3:    stx ntsc
        sty stepf
        rts

; TOD der CIA 1 starten und den Takt messen. Der Teiler steht dabei auf 50 Hz:
; ein Zehntel dauert dann 5 Netzperioden, also 100 ms bei 50 Hz und 83 ms bei 60 Hz.
; Gemessen wird mit Timer A/B der CIA 2 in Einheiten von 256 Systemtakten:
;   60 Hz: 321 (PAL-Quarz) / 333 (NTSC-Quarz)    50 Hz: 385 / 400
; Ergebnis: todmode = 1 (50 Hz), 2 (60 Hz) oder 0 (kein brauchbarer Takt).
tod_init:
        lda #0
        sta todmode
        lda CIA1CRB
        and #$7F                ; Schreiben stellt die Uhr
        sta CIA1CRB
        lda CIA1CRA
        ora #$80                ; Teiler fuer 50 Hz
        sta CIA1CRA
        lda #$01                ; Stunde 1 (Stunden werden nicht benutzt); haelt die Uhr an
        sta TODHR
        lda #0
        sta TODMIN
        sta TODSEC
        sta TOD10               ; Schreiben der Zehntel startet die Uhr

        jsr wait_tick           ; auf eine Zehntel-Flanke einrasten
        bcs td_none
        lda #$7F
        sta CIA2ICR             ; keine NMI-Quelle der CIA 2 freigeben
        lda #$FF
        sta CIA2TAL
        lda #$00
        sta CIA2TAH             ; Timer A: 256 Systemtakte je Durchlauf
        lda #$FF
        sta CIA2TBL
        sta CIA2TBH
        lda #$51                ; Timer B zaehlt Unterlaeufe von Timer A
        sta CIA2CRB
        lda #$11                ; Timer A zaehlt Systemtakte
        sta CIA2CRA
        jsr wait_tick           ; genau ein Zehntel abwarten
        php
        lda #$08                ; beide Timer anhalten (Grundzustand des Kernals)
        sta CIA2CRA
        sta CIA2CRB
        lda CIA2ICR             ; Unterlauf-Merker loeschen
        plp
        bcs td_none
        lda #$FF
        sec
        sbc CIA2TBL
        sta nlo
        lda #$FF
        sbc CIA2TBH
        sta nhi
        cmp #1                  ; gueltig sind 290..430, also $0122..$01AE
        bne td_none
        lda nlo
        cmp #$22
        bcc td_none
        cmp #$AF
        bcs td_none
        cmp #$67                ; Grenze 359
        bcs td_50
        lda CIA1CRA
        and #$7F                ; Teiler fuer 60 Hz
        sta CIA1CRA
        lda #2
        sta todmode
        rts
td_50:
        lda #1
        sta todmode
td_none:
        rts

; Wartet, bis die TOD-Zehntel wechseln. C=0: Wechsel, C=1: nichts nach etwa 1 Sekunde
wait_tick:
        lda TOD10
        sta tmp
        ldx #0
        ldy #0
wt1:    lda TOD10
        cmp tmp
        bne wt2
        inx
        bne wt1
        iny
        bne wt1
        sec
        rts
wt2:    clc
        rts

; Die eingegebene Zeit gilt ab jetzt: Sekunden auf 0, Taktquelle merken
clock_start:
        lda #0
        sta ss
        sta tenth
        sta jacc
        sta newsec
        sta newmin
        lda todmode
        beq cst_j
        lda TOD10
        and #$0F
        sta lastt
        rts
cst_j:  lda JIFFY
        sta lastt
        rts

; Zeit nachfuehren: vergangene Zehntel seit dem letzten Aufruf holen und
; ss/mm/hh weiterzaehlen. Muss oefter als alle 0,9 s aufgerufen werden.
timekeep:
        lda todmode
        beq tk_jiffy
        lda TOD10               ; TOD: Zehntel 0..9, Differenz modulo 10
        and #$0F
        tax
        sec
        sbc lastt
        bcs tk_t1
        adc #10
tk_t1:  stx lastt
        jmp tk_add
tk_jiffy:
        lda JIFFY               ; Jiffy-Uhr: 6 Jiffys = 1 Zehntel
        tax
        sec
        sbc lastt
        stx lastt
        clc
        adc jacc
        ldy #0
tk_j1:  cmp #6
        bcc tk_j2
        sbc #6
        iny
        bne tk_j1
tk_j2:  sta jacc
        tya
tk_add:
        tax                     ; X = Zahl der neuen Zehntel
        beq tk_done
tk_loop:
        inc tenth
        lda tenth
        cmp #10
        bcc tk_next
        lda #0
        sta tenth
        lda #1
        sta newsec
        inc ss
        lda ss
        cmp #60
        bcc tk_next
        lda #0
        sta ss
        lda #1
        sta newmin
        inc mm
        lda mm
        cmp #60
        bcc tk_next
        lda #0
        sta mm
        inc hh
        lda hh
        cmp #24
        bcc tk_next
        lda #0
        sta hh
tk_next:
        dex
        bne tk_loop
tk_done:
        rts

; Tastenabfrage, bei der die Uhr weiterlaeuft. A = Taste (nie 0)
getkey:
        jsr timekeep
        jsr GETIN
        cmp #0
        beq getkey
        rts

; Doppelpunkt aus der Sekunde ableiten
set_colon:
        lda ss
        and #1
        eor #1
        sta colon_on
        rts

; Zeigt waehrend der Eingabe unten an, womit die Uhr laeuft
show_base:
        ldx todmode
        lda basetab_lo,x
        sta gptr
        lda basetab_hi,x
        sta gptr+1
        lda #<(SCREEN+920)      ; Zeile 23
        sta rp
        lda #>(SCREEN+920)
        sta rp+1
        jsr puts
        ldx ntsc
        lda vidtab_lo,x
        sta gptr
        lda vidtab_hi,x
        sta gptr+1
        lda #<(SCREEN+960)      ; Zeile 24
        sta rp
        lda #>(SCREEN+960)
        sta rp+1
        jmp puts

basetab_lo: .byte <s_b0, <s_b1, <s_b2
basetab_hi: .byte >s_b0, >s_b1, >s_b2
vidtab_lo:  .byte <s_v0, <s_v1
vidtab_hi:  .byte >s_v0, >s_v1
s_b0:   .byte "Zeitbasis: Jiffy-Uhr (kein TOD-Takt)",0
s_b1:   .byte "Zeitbasis: TOD, Netz 50 Hz",0
s_b2:   .byte "Zeitbasis: TOD, Netz 60 Hz",0
s_v0:   .byte "Video: PAL",0
s_v1:   .byte "Video: NTSC",0

; ---------------------------------------------------------------
; Eingabe der Laufschrift-Texte
; ---------------------------------------------------------------
text_input:
        jsr ask_gap
        lda #<TEXTBUF
        sta bp
        lda #>TEXTBUF
        sta bp+1
        ldx #20
        jsr put_zeros           ; Vorlauf: 20 Luecken
        lda #0
        sta ntext

ti_next:
        ldx #0                  ; Zeilen 7..11 leeren
        lda #32
ti_c7:
        sta SCREEN+280,x
        inx
        cpx #240
        bne ti_c7
        lda #<s_text            ; Zeile 7: "Text n - bitte eingeben:"
        sta gptr
        lda #>s_text
        sta gptr+1
        lda #<(SCREEN+280)
        sta rp
        lda #>(SCREEN+280)
        sta rp+1
        jsr puts                ; Y = 5
        lda ntext
        clc
        adc #1
        cmp #10
        bcc ti_1digit
        lda #49                 ; "10"
        sta SCREEN+285
        lda #48
        sta SCREEN+286
        ldx #7
        jmp ti_rest
ti_1digit:
        clc
        adc #48
        sta SCREEN+285
        ldx #6
ti_rest:
        stx tmp
        lda #<s_rest
        sta gptr
        lda #>s_rest
        sta gptr+1
        lda #<(SCREEN+280)
        clc
        adc tmp
        sta rp
        lda #>(SCREEN+280)
        adc #0
        sta rp+1
        jsr puts
        lda #<s_hint            ; Zeile 9: Hinweis
        sta gptr
        lda #>s_hint
        sta gptr+1
        lda #<(SCREEN+400)      ; Zeile 10: Hinweis
        sta rp
        lda #>(SCREEN+400)
        sta rp+1
        jsr puts
        lda #<(SCREEN+360)      ; Zeile 9: Eingabe (Zeile 8 bleibt frei)
        sta rp
        lda #>(SCREEN+360)
        sta rp+1
        lda #0
        sta tlen

; Zeichensatz: Codes 1..26 = A-Z (Shift-Taste), 27..52 = a-z (ohne Shift),
; 53..62 = Satzzeichen (ptab_in), 63 = Punkt, 0 = Leerzeichen. ech = Bildschirmcode fuer die Anzeige.
ti_key:
        jsr getkey
        cmp #13
        bne :+
        jmp ti_enter
:       cmp #20
        bne :+
        jmp ti_del
:       cmp #32
        bne ti_nsp
        lda #0                  ; Leerzeichen = Luecke
        sta key
        lda #32
        sta ech
        jmp ti_store
ti_nsp:
        cmp #46                 ; Punkt = Code 63
        bne ti_nd
        lda #63
        sta key
        lda #46
        sta ech
        jmp ti_store
ti_nd:
        sta ech
        ldx #0
ti_sl:
        cmp ptab_in,x           ; Satzzeichen aus der Tabelle -> Codes 53..62
        beq ti_sym
        inx
        cpx #10
        bne ti_sl
        jmp ti_notalpha
ti_sym:
        txa
        clc
        adc #53
        sta key
        jmp ti_store
ti_notalpha:
        cmp #65
        bcc ti_ign
        cmp #91
        bcs ti_notup
        sec                     ; ohne Shift -> Kleinbuchstabe
        sbc #64
        sta ech
        clc
        adc #26
        sta key
        jmp ti_store
ti_notup:
        cmp #97
        bcc ti_shift
        cmp #123
        bcs ti_shift
        sec                     ; Kleinbuchstabe (PETSCII 97..122)
        sbc #96
        sta ech
        clc
        adc #26
        sta key
        jmp ti_store
ti_shift:
        cmp #193
        bcc ti_ign
        cmp #219
        bcs ti_ign
        sec                     ; Shift-Buchstabe -> Grossbuchstabe
        sbc #192
        sta key
        clc
        adc #64
        sta ech
        jmp ti_store
ti_ign:
        jmp ti_key
ti_store:
        lda tlen
        cmp #TEXTMAX
        bcs ti_ign
        ldy #0
        lda key
        sta (bp),y
        inc bp
        bne ti_ec
        inc bp+1
ti_ec:
        ldy tlen
        lda ech
        sta (rp),y
        inc tlen
        jmp ti_key

ti_del:
        lda tlen
        bne :+
        jmp ti_key
:       dec tlen
        lda bp
        bne ti_d1
        dec bp+1
ti_d1:
        dec bp
        ldy tlen
        lda #32
        sta (rp),y
        jmp ti_key

ti_enter:
        lda tlen
        bne ti_have
        lda ntext
        bne ti_end
        lda #0                  ; gar kein Text: Laufschrift aus
        sta scroll_on
        rts
ti_have:
        ldx gapg
        jsr put_zeros           ; Luecke zwischen Texten (Abstand)
        inc ntext
        lda ntext
        cmp #NTEXT
        beq ti_end
        lda #<s_more
        sta gptr
        lda #>s_more
        sta gptr+1
        lda #<(SCREEN+480)      ; Zeile 12
        sta rp
        lda #>(SCREEN+480)
        sta rp+1
        jsr ask_yn
        beq ti_end
        jmp ti_next
ti_end:
        ldx #20
        jsr put_zeros           ; Nachlauf: 20 Luecken
        lda bp
        sec
        sbc #20
        sta endp
        lda bp+1
        sbc #0
        sta endp+1
        lda #1
        sta scroll_on
        rts

; X Nullen an bp schreiben, bp weitersetzen
put_zeros:
        cpx #0
        beq pz3
        ldy #0
pz1:
        lda #0
        sta (bp),y
        inc bp
        bne pz2
        inc bp+1
pz2:
        dex
        bne pz1
pz3:
        rts

; Abstand zwischen Texten in Sekunden (Vorgabe 3). Ergebnis: gapg = Schritte
; (1 Schritt = 12 Bilder = 0,24 s). Eingabe: 1-2 Ziffern, RETURN.
ask_gap:
        lda #<s_gap1
        sta gptr
        lda #>s_gap1
        sta gptr+1
        lda #<(SCREEN+160)
        sta rp
        lda #>(SCREEN+160)
        sta rp+1
        jsr puts
        lda #<s_gap2
        sta gptr
        lda #>s_gap2
        sta gptr+1
        lda #<(SCREEN+200)
        sta rp
        lda #>(SCREEN+200)
        sta rp+1
        jsr puts
        sty tlen
        lda #0
        sta gapv
        sta gapn
ag1:
        jsr getkey
        cmp #13
        beq ag_done
        cmp #48
        bcc ag1
        cmp #58
        bcs ag1
        sta key
        lda gapn
        cmp #2
        bcs ag1
        ldy tlen
        lda key                 ; Ziffern haben denselben Bildschirmcode
        sta (rp),y
        inc tlen
        lda gapv                ; gapv = gapv*10 + Ziffer
        asl a
        sta tmp
        asl a
        asl a
        clc
        adc tmp
        sta gapv
        lda key
        sec
        sbc #48
        clc
        adc gapv
        sta gapv
        inc gapn
        jmp ag1
ag_done:
        lda gapn
        bne ag_have
        lda #3                  ; Vorgabe 3 Sekunden
        sta gapv
ag_have:
        lda gapv
        cmp #21
        bcc ag_ok
        lda #20
        sta gapv
ag_ok:
        ldx gapv
        lda gap_tab,x
        sta gapg
        rts

; Sekunden (0..20) -> Schritte: floor(Sekunden * 50 / 12)
gap_tab:
        .byte 0,4,8,12,16,20,25,29,33,37,41,45,50,54,58,62,66,70,75,79,83

; ---------------------------------------------------------------
; Text ab gptr (ASCII, 0-Ende) nach rp schreiben. Y = Laenge danach
; ---------------------------------------------------------------
puts:
        ldy #0
pu1:
        lda (gptr),y
        beq pu2
        cmp #96
        bcc pu4
        sec
        sbc #96                 ; Kleinbuchstabe -> Code 1..26
pu4:
        sta (rp),y
        iny
        jmp pu1
pu2:
        rts

; Ja/Nein: Frage ab gptr an rp, Antwort wird angehaengt. A=1 ja, A=0 nein
ask_yn:
        jsr puts
        sty tlen
ay1:
        jsr getkey
        cmp #106                ; j
        beq ayes
        cmp #74                 ; J
        beq ayes
        cmp #110                ; n
        beq ano
        cmp #78                 ; N
        beq ano
        jmp ay1
ayes:
        lda #74                 ; J (Grossbuchstabe)
        ldy tlen
        sta (rp),y
        lda #1
        rts
ano:
        lda #78                 ; N (Grossbuchstabe)
        ldy tlen
        sta (rp),y
        lda #0
        rts

; ---------------------------------------------------------------
; Eigener Zeichensatz: jeder Code s (1..63) wird zu 4 Zeichen:
; oben links (4s+0), oben rechts (4s+1), unten links (4s+2), unten rechts (4s+3).
; Vorlage: Grossbuchstaben-ROM bei $D000 (sichtbar bei $01=$33).
; Code 0 = Luecke (Slot 0), Slot 1 = voller Block (fuer die Uhr).
; ---------------------------------------------------------------
build_charset:
        sei
        lda $01
        sta wsave
        lda #$33                ; Zeichen-ROM sichtbar bei $D000
        sta $01

        lda #0
        ldy #0
bc_z:   sta CHARSET,y           ; Slots 0..3 leeren
        iny
        cpy #32
        bne bc_z
        lda #$FF
        ldy #0
bc_f:   sta CHARSET+8,y         ; Slot 1 = voller Block
        iny
        cpy #8
        bne bc_f

        lda #$08                ; Quelle: $D000 + 8 (Code 1, Grossbuchstaben)
        sta gptr
        lda #$D0
        sta gptr+1
        lda #$20                ; Ziel: $3000 + 32 (Code 1)
        sta rp
        lda #$30
        sta rp+1
        lda #1
        sta scnt

bc_s:
        ldy #0
bc_c:   lda (gptr),y            ; 8 Zeilen der Vorlage holen
        sta gbuf,y
        iny
        cpy #8
        bne bc_c

        ldy #0
bc_k:                           ; k = q*8 + r, q = Quadrant 0..3, r = Zeile 0..7
        tya
        lsr a
        lsr a
        lsr a
        lsr a                   ; A = k>>4
        asl a
        asl a                   ; * 4
        sta tmp
        tya
        and #7
        lsr a                   ; (k&7)>>1
        ora tmp
        tax
        lda gbuf,x
        sta bits
        tya
        and #8                  ; ungerade Quadrant = rechte Haelfte
        beq bc_hi
        lda bits
        and #15
        jmp bc_ex
bc_hi:
        lda bits
        lsr a
        lsr a
        lsr a
        lsr a
bc_ex:
        tax
        lda expt,x
        sta (rp),y
        iny
        cpy #32
        bne bc_k

        lda rp
        clc
        adc #32
        sta rp
        bcc bc_r
        inc rp+1
bc_r:
        lda gptr
        clc
        adc #8
        sta gptr
        bcc bc_r2
        inc gptr+1
bc_r2:
        inc scnt
        lda scnt
        cmp #27                 ; ab Code 27: Kleinbuchstaben a..z aus $D800
        bne bc_m2
        lda #$08
        sta gptr
        lda #$D8
        sta gptr+1
bc_m2:
        lda scnt
        cmp #53
        bcc bc_m3
        cmp #63
        bcs bc_m3
        sec                     ; Codes 53..62: Satzzeichen aus ptab_in
        sbc #53
        tax
        lda ptab_in,x
        jsr setsrc
bc_m3:
        lda scnt
        cmp #63                 ; Code 63 = Punkt (ROM-Zeichen 46)
        bne bc_m4
        lda #46
        jsr setsrc
bc_m4:
        lda scnt
        cmp #64
        beq bc_done
        jmp bc_s
bc_done:
        lda wsave
        sta $01
        cli
        rts

; A = ROM-Zeichencode -> gptr = $D000 + 8*A
setsrc:
        sta tmp
        asl a
        asl a
        asl a
        sta gptr
        lda tmp
        lsr a
        lsr a
        lsr a
        lsr a
        lsr a
        clc
        adc #$D0
        sta gptr+1
        rts

; ---------------------------------------------------------------
; Laufschrift: Fenster bei sp (20 Zeichen = 40 Spalten), Richtung: nach links
; ---------------------------------------------------------------
scroll_step:
        inc sp
        bne ss_chk
        inc sp+1
ss_chk:
        lda sp
        cmp endp
        bne scroll_draw
        lda sp+1
        cmp endp+1
        bne scroll_draw
        lda #<TEXTBUF           ; am Ende: wieder von vorn
        sta sp
        lda #>TEXTBUF
        sta sp+1
scroll_draw:
        ldy #0
sd1:
        lda (sp),y
        beq sd_blank
        asl a
        asl a
        sta tmp
        tya
        asl a
        tax
        lda tmp
        sta WTOP,x
        clc
        adc #1
        sta WTOP+1,x
        lda tmp
        clc
        adc #2
        sta WBOT,x
        lda tmp
        clc
        adc #3
        sta WBOT+1,x
        jmp sd_next
sd_blank:
        tya
        asl a
        tax
        lda #0
        sta WTOP,x
        sta WTOP+1,x
        sta WBOT,x
        sta WBOT+1,x
sd_next:
        iny
        cpy #20
        bne sd1
        rts

; ---------------------------------------------------------------
; Uhr: Ziffern 6x10 Zeichen, Startzeile 5
; A = Ziffer (0..11), X = Startspalte
; ---------------------------------------------------------------
draw_big:
        sta dsel
        stx xcol
        asl a
        asl a
        clc
        adc dsel                ; A = dsel*5
        clc
        adc #<glyphs
        sta gptr
        lda #>glyphs
        adc #0
        sta gptr+1
        lda #<(SCREEN+200)
        clc
        adc xcol
        sta rp
        lda #>(SCREEN+200)
        adc #0
        sta rp+1
        lda #0
        sta rowidx
db_row:
        lda rowidx
        lsr a
        tay
        lda (gptr),y            ; Quellzeile = rowidx/2
        sta bits
        lda #4
        sta mask
        ldy #0
db_pair:
        lda bits
        and mask
        beq db_z
        lda #1                  ; Block
        bne db_w
db_z:
        lda #0                  ; Luecke
db_w:
        sta (rp),y
        iny
        sta (rp),y
        iny
        lsr mask
        cpy #6
        bne db_pair
        lda rp
        clc
        adc #40
        sta rp
        bcc db_r2
        inc rp+1
db_r2:
        inc rowidx
        lda rowidx
        cmp #10
        bne db_row
        rts

draw_all:
        lda hh
        jsr div10
        sta ones
        txa
        ldx #4
        jsr draw_big
        lda ones
        ldx #11
        jsr draw_big
        jsr draw_colon
        lda mm
        jsr div10
        sta ones
        txa
        ldx #25
        jsr draw_big
        lda ones
        ldx #32
        jsr draw_big
        rts

; Doppelpunkt an oder aus (Ziffer 10 = an, 11 = leer)
draw_colon:
        lda colon_on
        beq colon_off
        lda #10
        bne colon_do
colon_off:
        lda #11
colon_do:
        ldx #18
        jmp draw_big

; ---------------------------------------------------------------
; Feinscroll gegen Einbrennen: jede Minute ein Pixel weiter
; ---------------------------------------------------------------
shift_step:
        inc shift
        jsr apply_shift
        rts

apply_shift:
        lda shift
        and #7
        sta tmp
        lda $D016
        and #%11111000
        ora tmp
        sta $D016
        lda shift
        lsr a
        lsr a
        lsr a
        and #7
        sta tmp
        lda $D011
        and #%11111000
        ora tmp
        sta $D011
        rts

; Wartet, bis ein neues Bild beginnt: erst Rasterzeile >= 256, dann Ruecksprung
; auf Zeile 0. Das Fenster ist viele Zeilen breit, ein Interrupt verdeckt es nicht.
wait_frame:
wf1:
        bit $D011
        bpl wf1
wf2:
        bit $D011
        bmi wf2
        rts

; A = Zahl (0..99) -> A = Einer, X = Zehner
div10:
        ldx #0
d10:
        cmp #10
        bcc d10done
        sbc #10
        inx
        jmp d10
d10done:
        rts

; 5 Zeilen pro Ziffer, 3 Spalten, Bit 4/2/1 = linke/mittlere/rechte Spalte
glyphs:
        .byte 7,5,5,5,7         ; 0
        .byte 2,6,2,2,7         ; 1
        .byte 7,1,7,4,7         ; 2
        .byte 7,1,7,1,7         ; 3
        .byte 5,5,7,1,1         ; 4
        .byte 7,4,7,1,7         ; 5
        .byte 7,4,7,5,7         ; 6
        .byte 7,1,1,1,1         ; 7
        .byte 7,5,7,5,7         ; 8
        .byte 7,5,7,1,7         ; 9
        .byte 0,2,0,2,0         ; Doppelpunkt
        .byte 0,0,0,0,0         ; leer

; Verdopplung der 4 Bits: n -> 8 Bit (jedes Bit zweimal)
expt:
        .byte 0,3,12,15,48,51,60,63,192,195,204,207,240,243,252,255


; Satzzeichen fuer die Codes 53..62 (Eingabe = Bildschirmcode)
ptab_in:
        .byte 33,44,63,45,58,39,40,41,38,47     ; ! , ? - : ' ( ) & /

; Texte (ASCII, 0-Ende)
s_lauf: .byte "Laufschrift? (j/n) ",0
s_time: .byte "Uhrzeit? Bitte eingeben: ",0
s_text: .byte "Text ",0
s_rest: .byte " - bitte eingeben:",0
s_hint: .byte "ENTER = Fertig",0
s_more: .byte "Weiterer Text? (j/n) ",0
s_gap1: .byte "Abstand zwischen den Texten",0
s_gap2: .byte "Return=3 Sekunden oder eingeben: ",0

; Loescht den Bildschirm mit Code A, Farbe Weiss
clear_screen:
        sta tmp
        ldx #0
cs1:
        lda tmp
        sta SCREEN,x
        sta SCREEN+$100,x
        sta SCREEN+$200,x
        sta SCREEN+$300,x
        lda #1
        sta COLRAM,x
        sta COLRAM+$100,x
        sta COLRAM+$200,x
        sta COLRAM+$300,x
        inx
        bne cs1
        rts
