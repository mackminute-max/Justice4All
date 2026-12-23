"""Packs a Godot web export into one HTML file that opens with a double-click.

godot --headless --path . --export-release Web export/web/index.html
python3 tools/pack_html.py export/web export/crime-and-justice.html
"""

import base64
import gzip
import pathlib
import sys

LOADER = """
<script>
// Browsers block fetch() on file:// pages, so the engine files are served from this page.
const packed = {%s};
async function unpack(name) {
	const bytes = Uint8Array.from(atob(packed[name]), (c) => c.charCodeAt(0));
	const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'));
	const type = name.endsWith('.wasm') ? 'application/wasm' : name.endsWith('.js') ? 'text/javascript' : 'application/octet-stream';
	return new Response(await new Response(stream).arrayBuffer(), { headers: { 'Content-Type': type } });
}
const nameOf = (url) => String(url.url || url).split('/').pop().split('?')[0];
const realFetch = window.fetch;
window.fetch = (url, options) => (nameOf(url) in packed ? unpack(nameOf(url)) : realFetch(url, options));
if (window.AudioWorklet) {
	const realAdd = AudioWorklet.prototype.addModule;
	AudioWorklet.prototype.addModule = async function (url, options) {
		if (!(nameOf(url) in packed)) return realAdd.call(this, url, options);
		const code = await (await unpack(nameOf(url))).text();
		return realAdd.call(this, 'data:text/javascript,' + encodeURIComponent(code), options);
	};
}
</script>
"""


def main(source: pathlib.Path, target: pathlib.Path) -> None:
    html = (source / "index.html").read_text(encoding="utf-8")
    engine = (source / "index.js").read_text(encoding="utf-8").replace("</script", "<\\/script")
    names = ["index.wasm", "index.pck", *(p.name for p in source.glob("*.worklet.js"))]
    packed = ",".join(
        f'"{name}":"{base64.b64encode(gzip.compress((source / name).read_bytes(), 9)).decode()}"' for name in names
    )
    tag = '<script src="index.js"></script>'
    if tag not in html:
        sys.exit("The Godot page layout changed: engine script tag not found")
    html = html.replace(tag, LOADER % packed + "<script>" + engine + "</script>")
    for icon in ("index.icon.png", "index.apple-touch-icon.png", "index.png"):
        path = source / icon
        if path.exists():
            html = html.replace(f'"{icon}"', '"data:image/png;base64,%s"' % base64.b64encode(path.read_bytes()).decode())
    target.write_text(html, encoding="utf-8")
    print(f"{target}: {target.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
