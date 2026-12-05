use macroquad::prelude::*;

const PLAYER_SPEED: f32 = 5.0;
const CHEST_POS: Vec3 = vec3(4.0, 0.0, -3.0);
const SLIME_POS: Vec3 = vec3(-4.0, 0.65, -2.0);

#[derive(Clone, Copy)]
struct DropItem {
    name: &'static str,
    rarity: &'static str,
    weight: u32,
    color: Color,
}

const DROPS: [DropItem; 7] = [
    DropItem { name: "Pocao pequena", rarity: "Comum", weight: 6000, color: GRAY },
    DropItem { name: "Anel de cobre", rarity: "Incomum", weight: 2500, color: GREEN },
    DropItem { name: "Lamina do viajante", rarity: "Raro", weight: 1000, color: BLUE },
    DropItem { name: "Manto arcano", rarity: "Epico", weight: 350, color: PURPLE },
    DropItem { name: "Espada do dragao", rarity: "Lendario", weight: 120, color: GOLD },
    DropItem { name: "Olho do abismo", rarity: "Mitico", weight: 25, color: RED },
    DropItem { name: "Coracao divino", rarity: "Divino", weight: 5, color: YELLOW },
];

fn pick_drop() -> DropItem {
    let total: u32 = DROPS.iter().map(|d| d.weight).sum();
    let mut roll = macroquad::rand::gen_range(0, total);
    for item in DROPS {
        if roll < item.weight {
            return item;
        }
        roll -= item.weight;
    }
    DROPS[0]
}

fn draw_world(player: Vec3, chest_open: bool, time: f32) {
    clear_background(Color::from_rgba(135, 177, 210, 255));

    set_camera(&Camera3D {
        position: player + vec3(0.0, 7.0, 10.0),
        target: player + vec3(0.0, 0.7, -1.0),
        up: vec3(0.0, 1.0, 0.0),
        fovy: 55.0_f32.to_radians(),
        ..Default::default()
    });

    // Grass clearing and a simple grid for spatial reference.
    draw_plane(vec3(0.0, -0.06, 0.0), vec2(60.0, 60.0), None, Color::from_rgba(66, 112, 55, 255));
    draw_grid(30, 2.0, DARKGREEN, GRAY);

    // Stone tower in the distance.
    draw_cylinder(vec3(0.0, 3.0, -13.0), 1.6, 1.3, 6.0, None, Color::from_rgba(105, 105, 112, 255));
    draw_cylinder(vec3(0.0, 6.3, -13.0), 1.9, 0.0, 0.8, None, DARKGRAY);

    // Low-cost stylized trees.
    for (x, z) in [(-9.0, -5.0), (-12.0, 2.0), (10.0, -8.0), (12.0, 4.0), (7.0, 8.0)] {
        draw_cylinder(vec3(x, 0.8, z), 0.22, 0.18, 1.6, None, BROWN);
        draw_sphere(vec3(x, 2.0, z), 1.0, None, Color::from_rgba(35, 105, 48, 255));
    }

    // Chest.
    let chest_color = if chest_open { GRAY } else { GOLD };
    draw_cube(CHEST_POS + vec3(0.0, 0.45, 0.0), vec3(1.1, 0.8, 0.8), None, chest_color);
    draw_cube(CHEST_POS + vec3(0.0, 0.88, 0.0), vec3(1.16, 0.16, 0.84), None, BROWN);
    draw_cube(CHEST_POS + vec3(0.0, 0.48, 0.42), vec3(0.16, 0.3, 0.08), None, YELLOW);

    // Slime with a subtle bobbing animation.
    let bob = (time * 2.2).sin() * 0.08;
    draw_sphere(SLIME_POS + vec3(0.0, bob, 0.0), 0.66, None, Color::from_rgba(55, 205, 95, 255));
    draw_sphere(SLIME_POS + vec3(-0.22, 0.12 + bob, 0.54), 0.07, None, BLACK);
    draw_sphere(SLIME_POS + vec3(0.22, 0.12 + bob, 0.54), 0.07, None, BLACK);

    // Player placeholder model.
    draw_cube(player + vec3(0.0, 0.9, 0.0), vec3(0.7, 1.8, 0.5), None, Color::from_rgba(45, 85, 190, 255));
    draw_sphere(player + vec3(0.0, 1.95, 0.0), 0.34, None, Color::from_rgba(225, 190, 155, 255));

    set_default_camera();
}

fn read_mobile_controls() -> Vec2 {
    let screen = vec2(screen_width(), screen_height());
    let center = vec2(82.0, screen.y - 88.0);
    let radius = 58.0;
    if let Some(touch) = touches().first() {
        let delta = touch.position - center;
        if delta.length() < radius * 1.8 && touch.position.y > screen.y - 190.0 {
            return (delta / radius).clamp_length_max(1.0);
        }
    }
    Vec2::ZERO
}

fn draw_mobile_controls(movement: Vec2) {
    let screen = vec2(screen_width(), screen_height());
    let center = vec2(82.0, screen.y - 88.0);
    let radius = 58.0;
    draw_circle(center.x, center.y, radius, Color::from_rgba(15, 20, 30, 100));
    draw_circle_lines(center.x, center.y, radius, 3.0, LIGHTGRAY);
    let knob = if movement.length() > 0.05 {
        center + movement * 28.0
    } else {
        center
    };
    draw_circle(knob.x, knob.y, 23.0, Color::from_rgba(220, 225, 235, 175));
}

fn draw_hud(chest_open: bool, last_drop: Option<DropItem>, near_chest: bool) {
    let w = screen_width();
    draw_rectangle(12.0, 12.0, w - 24.0, 62.0, Color::from_rgba(12, 18, 28, 190));
    draw_text("ISEKAI: REBIRTH", 26.0, 40.0, 25.0, GOLD);
    draw_text("Prototipo 0.1  |  Explore a clareira", 26.0, 61.0, 16.0, WHITE);

    if near_chest && !chest_open {
        let button = Rect::new(w - 148.0, screen_height() - 142.0, 126.0, 66.0);
        draw_rectangle(button.x, button.y, button.w, button.h, Color::from_rgba(115, 75, 20, 225));
        draw_rectangle_lines(button.x, button.y, button.w, button.h, 3.0, GOLD);
        draw_text("ABRIR", button.x + 29.0, button.y + 42.0, 25.0, WHITE);
    }

    if let Some(item) = last_drop {
        draw_rectangle(14.0, 88.0, 300.0, 78.0, Color::from_rgba(10, 15, 24, 220));
        draw_text("DROP ENCONTRADO!", 26.0, 113.0, 18.0, LIGHTGRAY);
        draw_text(item.name, 26.0, 137.0, 21.0, item.color);
        draw_text(item.rarity, 26.0, 157.0, 16.0, item.color);
    }
}

#[macroquad::main("Isekai: Rebirth")]
async fn main() {
    let mut player = vec3(0.0, 0.0, 4.0);
    let mut chest_open = false;
    let mut last_drop: Option<DropItem> = None;
    let mut elapsed = 0.0_f32;

    loop {
        let dt = get_frame_time().min(0.05);
        elapsed += dt;

        let mut movement = Vec2::ZERO;
        if is_key_down(KeyCode::A) || is_key_down(KeyCode::Left) { movement.x -= 1.0; }
        if is_key_down(KeyCode::D) || is_key_down(KeyCode::Right) { movement.x += 1.0; }
        if is_key_down(KeyCode::W) || is_key_down(KeyCode::Up) { movement.y -= 1.0; }
        if is_key_down(KeyCode::S) || is_key_down(KeyCode::Down) { movement.y += 1.0; }
        let mobile_movement = read_mobile_controls();
        movement += mobile_movement;
        if movement.length() > 1.0 { movement = movement.normalize(); }

        player.x += movement.x * PLAYER_SPEED * dt;
        player.z += movement.y * PLAYER_SPEED * dt;
        player.x = player.x.clamp(-25.0, 25.0);
        player.z = player.z.clamp(-25.0, 25.0);

        let near_chest = player.distance(CHEST_POS) < 2.7;
        let button = Rect::new(screen_width() - 148.0, screen_height() - 142.0, 126.0, 66.0);
        let tapped_button = is_mouse_button_pressed(MouseButton::Left)
            && button.contains(mouse_position().into());
        let touch_button = touches().iter().any(|t| button.contains(t.position));
        if near_chest && !chest_open && (is_key_pressed(KeyCode::E) || tapped_button || touch_button) {
            let item = pick_drop();
            last_drop = Some(item);
            chest_open = true;
        }

        draw_world(player, chest_open, elapsed);
        draw_mobile_controls(mobile_movement);
        draw_hud(chest_open, last_drop, near_chest);
        next_frame().await;
    }
}
