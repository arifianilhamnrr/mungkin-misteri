"""Author original vector button caps. No downloaded fonts, art, or packages."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / 'assets/ui/input'
OUT.mkdir(parents=True, exist_ok=True)
DEFS = '''<defs><linearGradient id="cap" x2="0" y2="1"><stop stop-color="#454b51"/><stop offset="1" stop-color="#15181d"/></linearGradient><linearGradient id="rim" x2="0" y2="1"><stop stop-color="#9aa1a8"/><stop offset="1" stop-color="#343a40"/></linearGradient></defs>'''
paths = {
 'key_f': ('#e9e4d9', 'M26 43V21H40M26 31H37'),
 'key_e': ('#e9e4d9', 'M40 21H25V43H40M25 32H37'),
 'ps_triangle': ('#77cbb5', 'M32 19L46 42H18Z'),
 'ps_cross': ('#8ba9df', 'M23 23L41 41M41 23L23 41'),
 'xbox_a': ('#9ccf8e', 'M21 43L32 20L43 43M26 34H38'),
 'xbox_y': ('#dfc47e', 'M21 21L32 33L43 21M32 33V44'),
 'ps_r2': ('#e9e4d9', 'M18 42V23H25Q32 23 32 29Q32 34 25 34H18M25 34L33 42M38 26Q44 20 48 27Q50 31 38 41H49'),
 'xbox_rt': ('#e9e4d9', 'M16 43V23H23Q30 23 30 29Q30 34 23 34H16M23 34L31 43M35 23H51M43 23V43'),
 'touch': ('#e9e4d9', 'M28 38V22Q28 17 32 17Q36 17 36 22V32Q44 28 46 36L43 47H27L20 37Q19 32 24 33Z'),
 'pause': ('#e9e4d9', 'M26 23V42M38 23V42'),
}
for name, (color, glyph) in paths.items():
    if name.startswith('key_'):
        cap = '<rect x="8" y="9" width="48" height="48" rx="9" fill="#07090b"/><rect x="8" y="6" width="48" height="48" rx="9" fill="url(#rim)"/><rect x="10" y="8" width="44" height="42" rx="7" fill="url(#cap)"/><path d="M15 12H48" stroke="#ffffff" stroke-opacity=".15"/>'
    elif name in ('ps_r2', 'xbox_rt'):
        cap = '<path d="M12 8H51L57 49Q57 56 49 56H15Q7 56 7 49Z" fill="#07090b"/><path d="M12 5H51L57 46Q57 53 49 53H15Q7 53 7 46Z" fill="url(#rim)"/><path d="M14 8H49L54 44Q55 50 48 50H16Q10 50 10 44Z" fill="url(#cap)"/>'
    else:
        cap = '<circle cx="32" cy="35" r="26" fill="#07090b"/><circle cx="32" cy="31" r="26" fill="url(#rim)"/><circle cx="32" cy="31" r="23" fill="url(#cap)"/><path d="M16 16Q32 4 48 16" fill="none" stroke="#ffffff" stroke-opacity=".16"/>'
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">{DEFS}{cap}<path d="{glyph}" fill="none" stroke="{color}" stroke-width="2.8" stroke-linecap="round" stroke-linejoin="round"/></svg>'
    (OUT / f'{name}.svg').write_text(svg)
print(f'Authored {len(paths)} original SVG input assets in {OUT}')
