"""Draws one SVG map per site from trailtrack_eval: each route in the colour
of its trail signs, over the shared path network's shared segments in thick
grey, so the detected shared paths can be compared with the official site
maps.

Usage: python3 site_maps.py   (needs psql on PATH and DB_PASSWORD set)
Writes maps/<site>.svg next to this script.
"""

import json
import os
import pathlib
import subprocess

SITES = {
    "glenbarrow": ["Glenbarrow%", "Ridge of Capard%"],
    "monicknew": ["Monicknew%"],
    "oughaval": ["Oughaval%"],
}
SIGN_COLOURS = {
    "red": "#d32f2f", "blue": "#1976d2", "green": "#388e3c", "purple": "#7b1fa2",
    "orange": "#ef6c00", "brown": "#6d4c41", "yellow": "#f9a825", "black": "#212121",
}
FALLBACK = ["#00838f", "#ad1457", "#5d4037", "#455a64"]
SIZE = 900
OUT = pathlib.Path(__file__).resolve().parent / "maps"


def psql(sql):
    """Runs SQL against trailtrack_eval and returns its rows split on |."""
    env = dict(os.environ, PGPASSWORD=os.environ["DB_PASSWORD"])
    out = subprocess.run(["psql", "-h", os.environ.get("PGHOST", "localhost"), "-d", "trailtrack_eval",
                          "-At", "-v", "ON_ERROR_STOP=1", "-c", sql],
                         capture_output=True, text=True, env=env, check=True).stdout
    return [line.split("|") for line in out.splitlines()]


def colour(waymarking, index):
    """The arrow colour of the signs, or the background if the arrow is white."""
    words = (waymarking or "").lower().replace(",", " ").split()
    found = [w for w in words if w in SIGN_COLOURS]
    if "white" in words and found and words.index("white") < words.index(found[0]):
        return SIGN_COLOURS[found[0]]
    return SIGN_COLOURS[found[0]] if found else FALLBACK[index % len(FALLBACK)]


def draw(site, patterns):
    where = " OR ".join(f"name LIKE '{p}'" for p in patterns)
    (box,) = psql(f"""
        SELECT ST_XMin(e), ST_YMin(e), ST_XMax(e), ST_YMax(e)
        FROM (SELECT ST_Expand(ST_Extent(ST_Transform(geom, 2157)), 150) AS e FROM trails WHERE {where}) t""")
    x0, y0, x1, y1 = map(float, box)
    scale = (SIZE - 40) / max(x1 - x0, y1 - y0)
    clip = f"ST_MakeEnvelope({x0}, {y0}, {x1}, {y1}, 2157)"

    def path(geojson):
        """SVG path data for a GeoJSON MultiLineString in EPSG:2157."""
        return " ".join("M" + " L".join(f"{20 + (x - x0) * scale:.1f},{20 + (y1 - y) * scale:.1f}"
                                        for x, y in line)
                        for line in json.loads(geojson)["coordinates"])

    def lines(sql_geometry):
        """The line parts of a clipped geometry as GeoJSON."""
        return f"ST_AsGeoJSON(ST_Multi(ST_CollectionExtract(ST_Intersection({sql_geometry}, {clip}), 2)), 1)"

    shared = psql(f"""
        SELECT {lines("ST_Transform(s.geom, 2157)")}
        FROM trail_segments s
        WHERE (SELECT count(*) FROM trail_segment_routes r WHERE r.segment_id = s.id) > 1
          AND ST_Intersects(ST_Transform(s.geom, 2157), {clip})""")
    routes = psql(f"""
        SELECT name, waymarking, {lines("ST_Transform(geom, 2157)")}
        FROM trails WHERE ST_Intersects(ST_Transform(geom, 2157), {clip})
        ORDER BY ST_Length(geom) DESC""")

    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE + 460}" height="{SIZE}" '
           f'font-family="Helvetica, Arial, sans-serif" font-size="15">',
           f'<rect width="100%" height="100%" fill="white"/>']
    for (wkt,) in shared:
        svg.append(f'<path d="{path(wkt)}" fill="none" stroke="#9e9e9e" stroke-width="14" '
                   f'stroke-linecap="round" stroke-opacity="0.8"/>')
    for i, (name, waymarking, wkt) in enumerate(routes):
        c = colour(waymarking, i)
        svg.append(f'<path d="{path(wkt)}" fill="none" stroke="{c}" stroke-width="2.5"/>')
        y = 40 + 30 * i
        svg.append(f'<line x1="{SIZE}" y1="{y - 5}" x2="{SIZE + 40}" y2="{y - 5}" stroke="{c}" stroke-width="4"/>'
                   f'<text x="{SIZE + 50}" y="{y}">{name}</text>')
    svg.append(f'<text x="{SIZE - 20}" y="{SIZE - 10}" text-anchor="end" fill="#616161">'
               f'Grey: shared segments. 100 m = {100 * scale:.0f} px</text></svg>')
    OUT.mkdir(exist_ok=True)
    (OUT / f"{site}.svg").write_text("\n".join(svg))
    print(f"maps/{site}.svg: {len(routes)} routes, {len(shared)} shared segments")


if __name__ == "__main__":
    for site, patterns in SITES.items():
        draw(site, patterns)
