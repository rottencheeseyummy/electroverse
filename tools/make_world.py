"""Writes data/world/props.json: where every object of the facility stands.
Row: [asset, x, y, z, rotation in degrees, {extras}]. Run: python tools/make_world.py"""
import json, os, random
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); P = []; rnd = random.Random(4)
def put(a, x, y, z, r=0, **k): P.append([a, round(x, 3), round(y, 3), round(z, 3), r, k])
import math
def local(x, z, r, dx, dz): t = math.radians(r); return x + dx * math.cos(t) + dz * math.sin(t), z - dx * math.sin(t) + dz * math.cos(t)
def at(a, x, z, r, dx, y, dz, dr=0, **k): X, Z = local(x, z, r, dx, dz); put(a, X, y, Z, r + dr, **k)


def pc(x, z, r, desk=True, chair=True, dx=0.0):
    """Desk with a working computer: every monitor opens ELECTRO OS."""
    if desk: put("computer_desk", x, 0, z, r)
    at("monitor", x, z, r, dx, 0.758, -0.16, use={"type": "computer"}); at("keyboard", x, z, r, dx - 0.03, 0.758, 0.16); at("mouse", x, z, r, dx + 0.29, 0.758, 0.17)
    at("pc_tower", x, z, r, dx + 0.55, 0.0, -0.05, fan=True)
    if chair: at("office_chair_dark", x, z, r, dx, 0, 0.72, 180 + rnd.randint(-18, 18))
def bench(bid, x, z, r, stool=True):
    put("workbench", x, 0, z, r, bench=bid)
    if stool: at("lab_stool", x, z, r, -0.62, 0, 0.72, 0)


# --- reception
put("reception_desk", 4, 0, -6.4, 0, use={"type": "career", "size": [2.7, 1.3, 1.0], "at": [0, 0.6, -0.2]}); at("monitor", 4, -6.4, 0, 0.55, 0.755, -0.45, 180, use={"type": "computer"}); at("keyboard", 4, -6.4, 0, 0.55, 0.755, -0.68, 180); put("office_chair", 4.4, 0, -7.65, 10)
put("sofa", 1.2, 0, -4.2, 90); put("coffee_table", 2.55, 0, -4.2, 90); put("plant_big", 0.55, 0, -8.8); put("plant_big", 7.4, 0, -8.8, 40); put("wall_clock", 7.9, 2.35, -5.2, -90); put("poster_frame", 7.91, 1.55, -3.2, -90, print="poster_safety"); put("poster_frame", 7.91, 1.55, -4.0, -90, print="poster_ohm")
put("fire_extinguisher", 6.4, 0.55, -1.49, 180)
# --- classroom: lessons are shown on the projection screen
put("projection_screen", 8.1, 2.85, -4.3, 90, screen="lesson"); put("whiteboard", 8.09, 1.55, -7.6, 90); put("lectern", 9.5, 0, -6.55, 90, use={"type": "lesson"}); put("projector", 12.2, 3.2, -4.3, 90)
for i in range(3):
    for j in range(3):
        x, z = 11.4 + i * 1.75, -8.1 + j * 2.1; put("student_desk", x, 0, z, 90); put("office_chair", x + 0.62, 0, z, -90 + rnd.randint(-12, 12))
put("poster_frame", 16.91, 1.55, -3.4, -90, print="poster_resistor"); put("poster_frame", 16.91, 1.55, -4.4, -90, print="poster_pinout"); put("poster_frame", 16.91, 1.55, -5.4, -90, print="poster_ohm"); put("plant_big", 16.4, 0, -8.8)
# --- basic lab
bench("basic_a", 19.1, -8.88, 0); bench("basic_b", 21.6, -8.88, 0); put("workbench", 24.3, 0, -8.88, 0); at("soldering_station", 24.3, -8.88, 0, 0.1, 0.765, 0.05, use={"type": "solder", "size": [0.9, 0.5, 0.6]}); at("solder_spool", 24.3, -8.88, 0, 0.42, 0.765, 0.16); at("lab_stool", 24.3, -8.88, 0, 0, 0, 0.75)
pc(17.6, -5.4, 90); pc(17.6, -3.4, 90); put("parts_drawers", 25.65, 0, -3.1, -90, use={"type": "storage"}); put("storage_rack", 25.6, 0, -5.2, -90); put("poster_frame", 25.91, 1.6, -7.4, -90, print="poster_resistor"); at("toolbox", 24.3, -8.88, 0, -0.55, 0.765, 0.1); put("trash_bin", 23.0, 0, -8.95)
# --- advanced lab
bench("adv_a", 28.2, -8.88, 0); bench("adv_b", 31.2, -8.88, 0); pc(26.6, -5.4, 90); pc(26.6, -3.4, 90); put("storage_rack", 33.6, 0, -4.8, -90); put("parts_drawers", 33.65, 0, -2.8, -90, use={"type": "storage"}); put("poster_frame", 33.91, 1.6, -7.2, -90, print="poster_pinout"); put("plant_big", 33.4, 0, -8.7)
# --- storage
for x in (35.4, 37.4): put("storage_rack", x, 0, -9.05, 0)
for z in (-7.4, -5.4): put("storage_rack", 39.62, 0, z, -90)
put("parts_drawers", 34.35, 0, -6.6, 90, use={"type": "storage"}); put("parts_drawers", 34.35, 0, -5.6, 90, use={"type": "storage"}); put("parts_drawers", 34.35, 0, -4.6, 90, use={"type": "storage"}); put("toolbox", 34.4, 0.9, -5.6, 90); put("student_desk", 37.0, 0, -5.6, 0); put("toolbox", 36.8, 0.758, -5.6, 20); put("fire_extinguisher", 38.6, 0.55, -1.49, 180)
# --- presentation
put("projection_screen", 9.9, 2.85, 5.4, -90, screen="presentation"); put("lectern", 8.7, 0, 3.3, -90, use={"type": "present"}); put("projector", 5.8, 3.2, 5.4, -90)
for i in range(3):
    for j in range(4): put("office_chair", 5.9 - i * 1.25, 0, 3.3 + j * 1.35, 90 + rnd.randint(-8, 8))
put("sofa", 1.0, 0, 7.6, 90); put("plant_big", 0.55, 0, 5.6); put("plant_big", 9.4, 0, 8.8, 30); put("coffee_table", 2.2, 0, 7.6, 90)
# --- computer room
for x in (11.55, 13.5, 15.45): pc(x, 4.1, 0); pc(x, 7.0, 0)
put("plant_big", 16.5, 0, 8.8, 70); put("poster_frame", 16.91, 1.6, 2.6, -90, print="poster_pinout")
# --- IoT lab: router and broker are the live devices of the simulated network
bench("iot_a", 19.0, 8.88, 180); bench("iot_b", 22.6, 8.88, 180); pc(17.6, 4.4, 90); put("computer_desk", 17.6, 0, 6.6, 90)
at("wifi_router", 17.6, 6.6, 90, -0.4, 0.758, -0.1, use={"type": "router", "size": [0.3, 0.3, 0.25]}); at("broker_server", 17.6, 6.6, 90, 0.35, 0.758, -0.1, use={"type": "broker", "size": [0.35, 0.2, 0.35]}, fan=True)
put("storage_rack", 24.6, 0, 5.4, -90); put("parts_drawers", 24.65, 0, 3.4, -90, use={"type": "storage"}); put("plant_big", 24.4, 0, 8.7, 10); put("whiteboard", 24.9, 1.55, 7.4, -90) if False else None
# --- installation training
put("install_wall", 28.0, 0, 8.5, 180, bench="install_a"); put("distribution_box", 25.09, 1.55, 6.8, 90); put("electrical_panel", 25.3, 0, 4.6, 90); pc(30.4, 4.2, -90); put("storage_rack", 30.6, 0, 6.8, -90) ; put("poster_frame", 25.09, 1.6, 3.2, 90, print="poster_safety"); put("toolbox", 26.4, 0, 8.7, 200); put("fire_extinguisher", 27.7, 0.55, 1.49, 0)
# --- industrial workshop
put("control_cabinet", 33.6, 0, 8.7, 180, bench="ind_a"); put("motor_big", 35.6, 0, 8.4, 90, motor="ind_a"); put("conveyor", 37.6, 0, 6.3, 0, conveyor="ind_a"); put("electrical_panel", 31.3, 0, 5.4, 90); put("electrical_panel", 31.3, 0, 6.3, 90); pc(39.4, 3.6, -90); put("parts_drawers", 31.35, 0, 3.6, 90, use={"type": "storage"}); put("poster_frame", 31.09, 1.7, 7.6, 90, print="poster_safety"); put("cable_tray", 35.5, 2.75, 9.1, 0); put("toolbox", 39.4, 0, 8.7, -60); put("fire_extinguisher", 34.8, 0.55, 1.49, 0)
# --- corridor
put("entrance_door", 0, 0, 0, 90); put("plant_big", 0.6, 0, -1.0 + 1.75, 0) if False else None; put("wall_clock", 39.9, 2.4, 0, -90); [put("poster_frame", x, 1.6, z, r, print=t) for x, z, r, t in ((8.45, 1.31, 180, "poster_pinout"), (17.4, -1.31, 0, "poster_ohm"), (24.8, 1.31, 180, "poster_resistor"), (34.6, -1.31, 0, "poster_safety"))]; put("trash_bin", 7.4, 0, -1.1); put("trash_bin", 25.4, 0, 1.1)
json.dump(P, open(os.path.join(ROOT, "data/world/props.json"), "w"), separators=(",", ":")); print(len(P), "props")
