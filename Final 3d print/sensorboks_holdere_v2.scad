// ============================================================
//  KOMPONENTHOLDERE (hjørnestøttene) – til å printe separat og lime inn i kassa
//  Alle mål i mm. Holderne er de samme som ble fjernet fra kassa
//  (versjon 27): fire L-formede hjørner rundt hver komponent,
//  med en liten innoverkant (lip) øverst som holder komponenten nede.
//
//  part = "set"      -> alle holdere i sine riktige posisjoner (innvendige
//                       koordinater i kassa), klare for én felles print
//         "batteri", "arduino", "sd", "bmp388", "sht35", "bme280"
//                    -> én holder alene, flyttet til origo
//
//  Innvendige koordinater: (0,0) er innerste hjørne nede til venstre i
//  kassa, sett ovenfra. I kassa ligger holderne på gulvet, 2.4 mm over
//  undersiden. Posisjonene under er de samme som i kassa-filene.
//
//  Skygger (grå, vises bare i forhåndsvisning, kommer IKKE med i STL):
//  hulrommet, hjørnestolpene og komponentenes fotavtrykk.
// ============================================================

part = "set";
ref  = true;      // vis skygger i forhåndsvisning (påvirker ikke eksport)

$fn = 48;

// ---------- Kassamål (for skygger og posisjoner) ----------
L = 150;  W = 100;  wall = 2.4;
IW = L - 2*wall;  ID = W - 2*wall;
post_d = 10.5;  post_off = 7.5;

// ---------- Holderparametre ----------
c   = 0.6;    // klaring mellom komponent og holder
t   = 1.6;    // veggtykkelse på holderen
lip = 1;      // hvor langt innoverkanten øverst stikker inn
extra_h = 3;   // alle holdere er gjort 3 mm høyere enn før (batteri 8, Arduino/SD/BMP 23, SHT35/BME280 5)

// ---------- Komponenter [lengde, bredde, høyde] ----------
arduino = [68, 24, 30];
battery = [60, 32, 5];
sdmod   = [30, 25, 13];
bmp388  = [28, 25, 12];
sht35   = [42, 25, 7];
bme280  = [42, 25, 7];

// navn, px, py (komponentens nedre venstre hjørne, innvendig), størrelse, holderhøyde h, benlengde a
holders = [
    ["batteri", 12,  2,    battery, 5  + extra_h, 7],
    ["arduino", 3,   37,   arduino, 20 + extra_h, 5],
    ["sd",      12,  64,   sdmod,   20 + extra_h, 7],
    ["bmp388",  100, 3,    bmp388,  20 + extra_h, 7],
    ["sht35",   84,  37.5, sht35,   2  + extra_h, 7],
    ["bme280",  84,  66,   bme280,  2  + extra_h, 7]
];

// ============================================================
//  Holder: fire L-hjørner rundt komponenten
//  px,py = komponentens nedre venstre hjørne
// ============================================================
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
                // Innoverkant øverst
                translate([0, 0, h - lip_t]) {
                    cube([a + t, t + lip, lip_t]);
                    cube([t + lip, a + t, lip_t]);
                }
            }
}

module holder_of(p) {
    holder(p[1], p[2], p[3][0], p[3][1], h = p[4], c = c, t = t, a = p[5], lip = lip);
}

// Én holder flyttet slik at dens nedre venstre ytterkant ligger i origo
module alone(p) {
    translate([-(p[1] - c - t), -(p[2] - c - t), 0]) holder_of(p);
}

// ============================================================
//  Skygger (kun forhåndsvisning)
// ============================================================
module ghosts() {
    // Hulrommets omriss
    %difference() {
        cube([IW, ID, 0.4]);
        translate([0.8, 0.8, -1]) cube([IW - 1.6, ID - 1.6, 3]);
    }
    // Hjørnestolper (innvendige koordinater)
    %for (x = [post_off - wall, L - post_off - wall], y = [post_off - wall, W - post_off - wall])
        translate([x, y, 0]) cylinder(d = post_d, h = 0.6);
    // Komponentenes fotavtrykk
    %for (p = holders)
        translate([p[1], p[2], 0]) cube([p[3][0], p[3][1], 0.6]);
}

// ============================================================
//  Utvalg
// ============================================================
if (part == "set") {
    for (p = holders) holder_of(p);
    if (ref) ghosts();
} else if (part == "batteri") {
    alone(holders[0]);
} else if (part == "arduino") {
    alone(holders[1]);
} else if (part == "sd") {
    alone(holders[2]);
} else if (part == "bmp388") {
    alone(holders[3]);
} else if (part == "sht35") {
    alone(holders[4]);
} else if (part == "bme280") {
    alone(holders[5]);
}
