// ============================================================
//  SENSORBOKS – atmosfærisk refraktivitet (bachelorprosjekt)
//  VARIANT B (v39): mutter LIMES i toppen av stolpene (sekskantlomme i toppen)
//  Parametrisk OpenSCAD-modell. Alle mål i mm.
//
//  Bruk:  endre variabelen "part" under, trykk F5 (forhåndsvisning)
//         eller F6 (render) og så Fil > Eksporter > STL.
//
//  part = "assembly"  -> alt satt sammen (kun for visning)
//         "body"      -> bunn/kasse, klar for print
//         "lid"       -> lokk, klar for print (snudd opp-ned)
//         "hood"      -> ventilvern (print 2 stk)
//         "section"   -> snitt av kassa for å kontrollere rom
//
//  VIKTIG: Dette er en konseptmodell. Komponentmålene er arbeidsmål
//  (ikke databladmål). Kontroller mot de faktiske kortene før print,
//  og print gjerne en liten test først.
// ============================================================

part = "assembly";   // "assembly", "body", "lid", "hood", "section"

$fn = 48;

// ---------- Yttermål ----------
L        = 150;    // utvendig lengde (x)
W        = 100;    // utvendig bredde (y)
H_total  = 41;     // total høyde, kasse + lokk (økt: Arduino med USB er 30 mm høy)
wall     = 2.4;    // veggtykkelse
floor_t  = 2.4;    // bunntykkelse
lid_t    = 4;      // lokktykkelse (inkl. rom for pakningsspor)
corner_r = 3;      // utvendig hjørneradius

body_h   = H_total - lid_t;   // høyde på kassa
IW       = L - 2*wall;        // innvendig lengde
ID       = W - 2*wall;        // innvendig bredde

// ---------- Skruer / pakning ----------
post_d       = 10.5;   // diameter på skruestolper (økt fra 9 for å gi nok vegg rundt 7 mm mutter)
post_off     = 7.5;    // senter av stolpe fra ytterkant
insert_d     = 4.0;    // hull for M3 varmeinnlegg (bruk 2.7 for selvgjengende skrue)
insert_depth = 8;
nut_d        = 7.0;    // mutter: største diameter (oppgitt 7 mm)
nut_clear    = 0.4;    // klaring rundt mutteren (sekskantlomme = nut_d + nut_clear)
nut_h        = 2.4;    // muttertykkelse (M3 standardmutter)
nut_pocket_depth = 4;  // dybde på mutterlomma i toppen av stolpene
lid_hole_d   = 3.4;    // gjennomgangshull i lokk (M3)
rim_w        = 3.6;    // ekstra bredde innvendig topp-ranke (bærer pakningssporet)
rim_h        = 3;
gasket_d     = 3;      // EPDM-snor Ø3
groove_w     = 1.5;    // sporbredde (var 3.2)
groove_depth = 1.0;    // spordybde (tilbake til 1.0 mm; var 0.8 i v36–v38, og 2.0 i v35)
groove_from_edge = 3.0 - groove_w/2;   // sporets ytterkant fra lokkets ytterkant (sporet er sentrert 3.0 mm fra kanten)
// Avrunding av sporene:
groove_corner_r = post_off - (groove_from_edge + groove_w/2);   // radius på sporets midtlinje i hjørnene (konsentrisk med skruehullene = 4.5)
groove_fillet   = 1.0;    // avrunding av de innvendige hjørnene der skillevegg-sporene møter ytterkant-sporet (T-kryss)

// ---------- Festepunkter i lokkets hjørner (NYTT) ----------
ear_hole_d = 4;     // hull i hvert festepunkt (4 mm)
ear_r      = 4.5;   // radius på festepunktet (rundt hullet)
ear_c      = 3.5;   // hullets senter utenfor boksens hjørne (i x og y)
ear_t      = 3;     // tykkelse; flukter med lokkets overside

// ---------- Rom-oppdeling (innvendige koordinater) ----------
div_x   = 74;     // vegg mellom elektronikkrom (venstre) og høyre side
div_t   = 2.4;
pdiv_y  = 32;     // vegg mellom trykkrom (foran) og sensorrom (bak), høyre side

// ---------- Pakning langs skilleveggene (NYTT) ----------
// Skilleveggene får en bredere topp som bærer et pakningsspor i lokket.
// Sporet henger sammen med sporet rundt kanten (T-kryss).
div_top_w = 6;                              // må være >= groove_w + 2*1.4
vcx = wall + div_x + div_t/2;               // senterlinje (x) for vegg elektronikk | resten
hcy = wall + pdiv_y + div_t/2;              // senterlinje (y) for vegg trykkrom | sensorrom

// ---------- Komponenter [lengde, bredde, høyde] ----------
arduino = [68, 24, 30];   // 30 mm høy når USB er tilkoblet
battery = [60, 32, 5];
sdmod   = [30, 25, 13];
bmp388  = [28, 25, 12];
sht35   = [42, 25, 7];
bme280  = [42, 25, 7];   // foreløpig mål

// ---------- Ventil og åpninger ----------
valve_d    = 13;    // trykkventil: 13 mm hull
valve_x    = wall + 114 - 20;   // x-posisjon (globalt): flyttet 20 mm mot LED-hullene
valve_z    = 19;   // flyttet 5 mm opp fra 14
usb_access = true;  // åpning for USB i venstre vegg (dekk til ved flyging)
usb_z = 20;   // senterhøyde for USB-utgangen over bunnen av Arduino (oppgitt: ca. 2 cm)
usb_w = 10;  usb_h = 7;   // hull for USB-utgangen: 10 mm bredt, 7 mm høyt
cable_w = 12;  cable_h = 6;   // kabelhull i skillevegg: 12 mm bredt (var 6), 6 mm høyt

// ---------- Brukergrensesnitt i frontvegg (elektronikkrom) ----------
// Alle hull sitter i frontveggen (y = 0), over batteriet, slik at de kan
// sees og betjenes utenfra.
led_z       = 31;     // LED-sentre (hevet 4 mm fra 27)
rk_z        = 20.5;   // vippebryter-senter (flyttet 5 mm ned fra 25.5)
btn_z       = 17.5;   // loggeknapp/startknapp (hevet 4 mm fra 13.5)
led_d       = 5.2;    // hull til 5 mm LED (bruk 3.2 for 3 mm LED)
led_x       = [18, 25, 32];   // x-posisjon for de tre diodene
btn_d       = 15.5;   // startknapp: 15.5 mm diameter
btn_x       = 25;   // sentrert under midterste LED
// Vippebryter DPST. Utsparing VARIERER mellom RS PRO-modellene!
// Foreløpig verdi 19.4 x 13.1 (RS 0119701). SJEKK mot ditt databladet.
rk_w        = 30;     // bryteren er ca. 30 mm bred
rk_h        = 22;     // bryteren: 22 mm høy (30 mm bred)
rk_x        = 58;
rk_panel_t  = 1.5;    // tykkelse rundt bryteren (snap-in krever ofte tynn plate)

// ---------- Ventilasjon sensorrom ----------
slot_w = 3;  slot_h = 14;  slot_pitch = 7;  slot_z = 7;
boss_d = 7;  boss_len = 6;  boss_hole_d = 2.7;
vent_z_mid = 14;

// ============================================================
//  Hjelpemoduler
// ============================================================
module rrect(l, w, h, r) {
    hull() for (x = [r, l-r], y = [r, w-r])
        translate([x, y, 0]) cylinder(r = r, h = h);
}

// Hjørnestøtter som holder en komponent på plass.
// px,py = nedre venstre hjørne for komponenten (innvendige koordinater)
// h   = total høyde på hjørneveggene
// lip = hvor langt en liten kant øverst stikker innover (holder komponenten nede)
module holder(px, py, l, w, h = 4, c = 0.6, t = 1.6, a = 7, lip = 1) {
    lip_t = min(1.2, h / 2);   // tykkelse på innoverkanten
    x0 = px - c;  y0 = py - c;
    x1 = px + l + c;  y1 = py + w + c;
    cx = (x0 + x1) / 2;  cy = (y0 + y1) / 2;
    for (sx = [1, -1], sy = [1, -1])
        translate([cx, cy, 0]) scale([sx, sy, 1])
            translate([-(x1 - x0)/2 - t, -(y1 - y0)/2 - t, 0]) {
                cube([a + t, t, h]);
                cube([t, a + t, h]);
                // Innoverkant øverst (utkraging mot komponenten)
                translate([0, 0, h - lip_t]) {
                    cube([a + t, t + lip, lip_t]);
                    cube([t + lip, a + t, lip_t]);
                }
            }
}

// Plassering på høyre vegg: lokal x = utover, lokal y = langs veggen (u)
module on_right(y0) { translate([L, y0, 0]) children(); }
// Plassering på bakvegg: lokal x = utover (+y), lokal y = langs veggen mot -x
module on_rear(x1)  { translate([x1, W, 0]) rotate([0, 0, 90]) children(); }

// Ventilasjonsspalter, i lokalt system (n=0 er yttervegg)
module vent_cut(len) {
    for (u = [10 : slot_pitch : len - 10 - slot_w])
        translate([-wall - 0.5, u, slot_z]) cube([wall + 1, slot_w, slot_h]);
}
// Festebosser for vernet
module vent_bosses(len) {
    for (u = [3, len - 3])
        translate([-1, u, vent_z_mid]) rotate([0, 90, 0]) cylinder(d = boss_d, h = boss_len + 1);
}
module vent_boss_holes(len) {
    for (u = [3, len - 3])
        translate([boss_len - 4.8, u, vent_z_mid]) rotate([0, 90, 0]) cylinder(d = boss_hole_d, h = 6);
}

// Lengder på ventilert felt
vlen_right = 57;   vy0 = wall + pdiv_y + div_t;   // starter i sensorrommet
vlen_rear  = 62;   vx1 = 144;                      // høyre ende av bakvegg-feltet

// ============================================================
//  Kasse (bunn)
// ============================================================
module body() {
    difference() {
        union() {
            // Ytterskall
            difference() {
                rrect(L, W, body_h, corner_r);
                translate([wall, wall, floor_t]) cube([IW, ID, body_h]);
            }

            // Innvendig topp-ranke som bærer pakningssporet
            translate([wall, wall, body_h - rim_h])
                difference() {
                    cube([IW, ID, rim_h]);
                    translate([rim_w, rim_w, -1]) cube([IW - 2*rim_w, ID - 2*rim_w, rim_h + 2]);
                }

            // Skruestolper i hjørnene
            for (x = [post_off, L - post_off], y = [post_off, W - post_off])
                translate([x, y, 0]) cylinder(d = post_d, h = body_h);

            // Skillevegg: elektronikk | resten
            translate([wall + div_x, wall, 0]) cube([div_t, ID, body_h]);
            // Skillevegg: trykkrom | sensorrom (kun høyre side)
            translate([wall + div_x + div_t, wall + pdiv_y, 0])
                cube([IW - div_x - div_t, div_t, body_h]);

            // NYTT: bredere topp på skilleveggene som bærer pakningen
            translate([vcx - div_top_w/2, wall, body_h - rim_h])
                cube([div_top_w, ID, rim_h]);
            translate([vcx, hcy - div_top_w/2, body_h - rim_h])
                cube([L - wall - vcx, div_top_w, rim_h]);

            // Komponentholdere er fjernet (modulen holder() er ikke lenger i bruk).
            // Skilleveggene er beholdt.

            // Festebosser for ventilvern
            on_right(vy0) vent_bosses(vlen_right);
            on_rear(vx1)  vent_bosses(vlen_rear);
        }

        // LØSNING B – MUTTER LIMT I TOPPEN:
        // Sekskantlomme åpen mot toppen av stolpen (mutteren limes inn fra oversiden, før lokket settes på).
        // Under lomma går et 4 mm hull hele veien ned gjennom bunnen (skruespissen får plass).
        for (x = [post_off, L - post_off], y = [post_off, W - post_off]) {
            translate([x, y, body_h - nut_pocket_depth]) cylinder(d = nut_d + nut_clear, h = nut_pocket_depth + 1, $fn = 6);
            translate([x, y, -1]) cylinder(d = insert_d, h = body_h + 2);
        }

        // Trykkventil i frontvegg (y = 0), midt i trykkrommet
        translate([valve_x, -1, valve_z]) rotate([-90, 0, 0]) cylinder(d = valve_d, h = wall + 2);

        // Tre LED-hull i frontvegg
        for (x = led_x)
            translate([x, -1, led_z]) rotate([-90, 0, 0]) cylinder(d = led_d, h = wall + 2);

        // Trykknapp i frontvegg
        translate([btn_x, -1, btn_z]) rotate([-90, 0, 0]) cylinder(d = btn_d, h = wall + 2);

        // Vippebryter i frontvegg, med utfreset innside slik at platen blir tynn rundt bryteren
        translate([rk_x - rk_w/2, -1, rk_z - rk_h/2]) cube([rk_w, wall + 2, rk_h]);
        translate([rk_x - rk_w/2 - 1.5, rk_panel_t, rk_z - rk_h/2 - 0.5])
            cube([rk_w + 3, wall, min(rk_h + 2, body_h - 1.5 - (rk_z - rk_h/2 - 0.5))]);

        // USB-åpning i venstre vegg
        if (usb_access)
            translate([-1, wall + 49 - usb_w/2, floor_t + usb_z - usb_h/2]) cube([wall + 2, usb_w, usb_h]);   // sentrert på Arduino (y = 49)

        // Kabelhull i skillevegg (venstre/høyre): dobbelt så brede som før (12 mm), samme senter og høyde
        translate([wall + div_x - 1, wall + 15 - cable_w/2, 5]) cube([div_t + 2, cable_w, cable_h]);   // BMP388-kabel
        translate([wall + div_x - 1, wall + 43 - cable_w/2, 5]) cube([div_t + 2, cable_w, cable_h]);   // SHT35/BME280-kabler

        // Ventilasjonsspalter
        on_right(vy0) vent_cut(vlen_right);
        on_rear(vx1)  vent_cut(vlen_rear);

        // Hull i bossene
        on_right(vy0) vent_boss_holes(vlen_right);
        on_rear(vx1)  vent_boss_holes(vlen_rear);
    }
}

// ============================================================
//  Lokk (montert posisjon: undersiden med pakningsspor vender ned)
// ============================================================
// Senter for festepunktene [x, y] og tilhørende hjørnesenter på lokket
ear_pos = [
    [-ear_c,    -ear_c,     corner_r,     corner_r],
    [L + ear_c, -ear_c,     L - corner_r, corner_r],
    [-ear_c,    W + ear_c,  corner_r,     W - corner_r],
    [L + ear_c, W + ear_c,  L - corner_r, W - corner_r]
];

// 2D-form for pakningssporet (sett fra undersiden av lokket)
module rr2d(l, w, r) {
    hull() for (x = [r, l - r], y = [r, w - r])
        translate([x, y]) circle(r = r);
}

module groove_2d() {
    // Lukking (offset ut og inn) runder de innvendige hjørnene i T-kryssene med radius groove_fillet
    offset(r = -groove_fillet) offset(delta = groove_fillet)
    union() {
        // Ytterring med runde hjørner
        difference() {
            translate([groove_from_edge, groove_from_edge])
                rr2d(L - 2*groove_from_edge, W - 2*groove_from_edge, groove_corner_r + groove_w/2);
            translate([groove_from_edge + groove_w, groove_from_edge + groove_w])
                rr2d(L - 2*(groove_from_edge + groove_w), W - 2*(groove_from_edge + groove_w),
                     groove_corner_r - groove_w/2);
        }
        // Spor over skilleveggene
        translate([vcx - groove_w/2, groove_from_edge])
            square([groove_w, W - 2*groove_from_edge]);
        translate([vcx, hcy - groove_w/2])
            square([L - groove_from_edge - vcx, groove_w]);
    }
}

module lid() {
    difference() {
        union() {
            rrect(L, W, lid_t, corner_r);
            // Festepunkter: forbindes med lokkets hjørne
            for (e = ear_pos)
                hull() {
                    translate([e[0], e[1], lid_t - ear_t]) cylinder(r = ear_r, h = ear_t);
                    translate([e[2], e[3], lid_t - ear_t]) cylinder(r = corner_r, h = ear_t);
                }
        }

        // Hull i festepunktene
        for (e = ear_pos)
            translate([e[0], e[1], -1]) cylinder(d = ear_hole_d, h = lid_t + 2);

        // Pakningsspor på undersiden: ytterring med runde hjørner + spor over skilleveggene,
        // med avrundede T-kryss
        translate([0, 0, -0.01])
            linear_extrude(height = groove_depth + 0.01)
                groove_2d();

        // Skruehull med forsenkning
        for (x = [post_off, L - post_off], y = [post_off, W - post_off])
            translate([x, y, 0]) {
                translate([0, 0, -1]) cylinder(d = lid_hole_d, h = lid_t + 2);
                translate([0, 0, lid_t - 1.8]) cylinder(d1 = lid_hole_d, d2 = 6.2, h = 1.81);
            }
    }
}

// ============================================================
//  Ventilvern (stengt mot regn ovenfra, åpent rundt kantene)
// ============================================================
module hood_local(len) {
    difference() {
        union() {
            // Plate foran spaltene
            translate([boss_len, 0, vent_z_mid - 9]) cube([2, len, 18]);
            // Tak mot regn ovenfra
            translate([0.5, 0, vent_z_mid + 9]) cube([boss_len + 2 - 0.5, len, 2]);
        }
        for (u = [3, len - 3])
            translate([boss_len - 1, u, vent_z_mid]) rotate([0, 90, 0]) cylinder(d = 3.4, h = 4);
    }
}
// Vernet lagt flatt for print (plata ned)
module hood_print(len = 57) {
    translate([vent_z_mid + 11, 0, 0]) rotate([0, -90, 0]) hood_local(len);
}

// ============================================================
//  Visning
// ============================================================
module lid_print() {
    // Snudd slik at lokkets flate side ligger mot printplaten
    translate([0, W, lid_t]) rotate([180, 0, 0]) lid();
}

if (part == "body") {
    body();
} else if (part == "lid") {
    lid_print();
} else if (part == "hood") {
    hood_print(vlen_right);
    translate([0, vlen_right + 10, 0]) hood_print(vlen_rear);
} else if (part == "section") {
    // Snitt, for å se rommene
    intersection() {
        body();
        translate([-1, -1, -1]) cube([L + 2, W + 2, floor_t + 30]);
    }
} else {
    // assembly
    color("SteelBlue") body();
    color("Gainsboro", 0.6) translate([0, 0, body_h + 8]) lid();   // løftet for innsyn
    color("Orange")  on_right(vy0) hood_local(vlen_right);
    color("Orange")  on_rear(vx1)  hood_local(vlen_rear);
    // Komponentrepresentasjon (grov)
    translate([wall, wall, floor_t]) {
        color("Green")  translate([3, 37, 0])  cube(arduino);
        color("Red")    translate([12, 2, 0])  cube(battery);
        color("Purple") translate([12, 64, 0]) cube(sdmod);
        color("Yellow") translate([100, 3, 0]) cube(bmp388);
        color("Cyan")   translate([84, 37.5, 0]) cube(sht35);
        color("Cyan")   translate([84, 66, 0]) cube(bme280);
    }
}
