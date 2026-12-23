"""Writes the README's SVGs: the architecture, the demo's real output, and the quality-gate numbers.
Run from the package root: python3 Scripts/screenshots.py Scripts/demo-output.txt Scripts/gates.json (a list of [gate, value])."""
import sys, html

FONT = "font-family=\"SFMono-Regular,Menlo,Consolas,monospace\""

def esc(text):
    # Raw consecutive spaces collapse in SVG text: every space becomes a numeric no-break space.
    out = html.escape(text, quote=False)
    return out.replace(" ", "&#160;").replace("—", "&#8212;").replace("→", "&#8594;")

def terminal(lines, title, path, width=1180):
    height = 60 + 18 * len(lines)
    rows = []
    for i, line in enumerate(lines):
        color = "#e6e6e6"
        if "WRONG" in line: color = "#ff7b72"
        elif line.strip().startswith("ok"): color = "#7ee787"
        elif "check" in line[:9] or "->" in line: color = "#f2cc60"
        elif line.endswith(")") and ":" in line and not line.startswith(" "): color = "#79c0ff"
        rows.append(f'<text x="20" y="{62 + 18 * i}" fill="{color}" {FONT} font-size="13">{esc(line)}</text>')
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">
<rect width="{width}" height="{height}" rx="10" fill="#0d1117"/>
<rect width="{width}" height="32" rx="10" fill="#161b22"/>
<circle cx="20" cy="16" r="6" fill="#ff5f56"/><circle cx="40" cy="16" r="6" fill="#ffbd2e"/><circle cx="60" cy="16" r="6" fill="#27c93f"/>
<text x="84" y="21" fill="#8b949e" {FONT} font-size="13">{esc(title)}</text>
{chr(10).join(rows)}
</svg>
'''
    open(path, "w").write(svg)

def box(x, y, w, h, title, lines, fill):
    parts = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="{fill}" stroke="#30363d"/>',
             f'<text x="{x + 12}" y="{y + 22}" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="15" font-weight="bold">{esc(title)}</text>']
    for i, line in enumerate(lines):
        parts.append(f'<text x="{x + 12}" y="{y + 44 + 17 * i}" fill="#c9d1d9" {FONT} font-size="12">{esc(line)}</text>')
    return "\n".join(parts)

def arrow(x1, y1, x2, y2):
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#8b949e" stroke-width="2" marker-end="url(#a)"/>'

def architecture(path):
    w, h = 1180, 560
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
             '<defs><marker id="a" markerWidth="10" markerHeight="8" refX="9" refY="4" orient="auto"><path d="M0,0 L10,4 L0,8 z" fill="#8b949e"/></marker></defs>',
             f'<rect width="{w}" height="{h}" fill="#0d1117"/>',
             f'<text x="20" y="34" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="20" font-weight="bold">ComposeKernelClaimKit &#8212; what an answer says about a Compose service&#8217;s ulimits, sysctls and shm_size</text>',
             box(20, 60, 270, 130, "Answer + question", ["prose sentences and lists", "fenced compose files", "earlier turns (KernelLedger)"], "#1f2937"),
             box(330, 60, 330, 130, "SceneReader", ["gate: Docker/Compose + limit words", "ulimits / sysctls / shm_size = Compose", "k8s, systemd, limits.conf:", "  only sentences naming Docker", "Compose v1 / Podman / rootless: silent"], "#1e3a5f"),
             box(700, 60, 460, 130, "Measured: Compose 2.32.4, Engine 27.4 (87 cases)", ["config --format json, then create / up -d", "a probe in the container: /proc/self/limits,", "  /proc/sys, /dev/shm, forks, ulimit changes", "exec and restart; two services, one uid"], "#3b2f5e"),
             box(20, 250, 560, 150, "Statements (29 claims, FactReader)", ["subject + needed words + polarity phrase", "negated phrases listed with the opposite kind", "\"Yes.\" / \"It doesn\u2019t.\" state the question", "pronouns, conditions, negated leads, history", "\"no limit\", \"no space left\" read as values"], "#14532d"),
             box(600, 250, 560, 150, "The answer's own compose file", ["soft or hard missing, soft above hard", "nofile: -1, nofile above fs.nr_open, unknown name", "ulimits as a list, ulimit: / sysctl: / shm-size:", "vm.* / fs.* / kernel.pid_max under sysctls", "net.* with network_mode: host, ip_forward: true"], "#14532d"),
             box(20, 450, 560, 90, "KernelReport", ["findings: holds / wrong + correction", "verdict: noClaims / verified / wrong"], "#7c2d12"),
             box(600, 450, 560, 90, "KernelLedger (actor)", ["a later turn without its own marker keeps only repeats", "statistics: reviews, claims, flagged, repeated"], "#7c2d12"),
             arrow(290, 125, 330, 125), arrow(660, 125, 700, 125),
             arrow(495, 190, 300, 250), arrow(495, 190, 880, 250),
             arrow(300, 400, 300, 450), arrow(880, 400, 880, 450),
             '</svg>']
    open(path, "w").write("\n".join(parts) + "\n")

def gates(path, rows):
    w = 1180
    h = 70 + 34 * len(rows)
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
             f'<rect width="{w}" height="{h}" rx="10" fill="#0d1117"/>',
             f'<text x="20" y="36" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="20" font-weight="bold">Quality gates (measured {esc("2026-12-23")})</text>']
    for i, (gate, value) in enumerate(rows):
        y = 70 + 34 * i
        parts.append(f'<rect x="20" y="{y}" width="{w - 40}" height="28" rx="5" fill="#161b22"/>')
        parts.append(f'<text x="34" y="{y + 19}" fill="#7ee787" {FONT} font-size="14">&#10003;</text>')
        parts.append(f'<text x="60" y="{y + 19}" fill="#c9d1d9" {FONT} font-size="14">{esc(gate)}</text>')
        parts.append(f'<text x="520" y="{y + 19}" fill="#ffffff" {FONT} font-size="14">{esc(value)}</text>')
    parts.append('</svg>')
    open(path, "w").write("\n".join(parts) + "\n")

if __name__ == "__main__":
    import json
    lines = open(sys.argv[1]).read().rstrip("\n").split("\n")
    terminal(lines, "$ swift run ComposeKernelClaimDemo", "Screenshots/demo-output.svg", width=1500)
    architecture("Screenshots/architecture.svg")
    gates("Screenshots/quality-gates.svg", [tuple(row) for row in json.load(open(sys.argv[2]))])
