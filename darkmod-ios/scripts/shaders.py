"""Build the iOS ES 3.0 shader override from the pinned mobile renderer."""
from pathlib import Path
import sys
from zipfile import ZipFile, ZIP_DEFLATED


def adapt(path, source):
    source = source.replace("#version 320 es", "#version 300 es")
    if path.endswith("bloom_upsample.frag.glsl"):
        offset = "vec2 offset = vec2(0.5, 0.5) / vec2(textureSize(u_blurredTexture, 0));"
        source = source.replace(offset, "").replace("void main() {", "void main() {\n    " + offset)
    if path.endswith("volumetric_blur.fs"):
        source = source.replace("i * delta", "float(i) * delta").replace("i/u_blurSigma", "float(i)/u_blurSigma")
    if path.endswith("volumetric_compositing.fs"):
        source = source.replace("(texel + vec2(0.5))", "(vec2(texel) + vec2(0.5))")
        source = source.replace("vec2(0.5) - rightBlock", "vec2(0.5) - vec2(rightBlock)")
    if path.endswith("volumetric_raymarching.fs"):
        source = source.replace("(i + frac) / samplesNum", "(float(i) + frac) / float(samplesNum)")
        source = source.replace("color / samplesNum", "color / float(samplesNum)")
        source = source.replace("vec2(0.5), 10000)", "vec2(0.5), 10000.0)")
        source = source.replace("mix(exponential, 1, transition)", "mix(exponential, 1.0, transition)")
    if path.endswith("tdm_shadowmaps.glsl"):
        source = source.replace("#if TDM_allow_ARB_texture_gather", "#if defined(TDM_allow_ARB_texture_gather) && TDM_allow_ARB_texture_gather")
        source = source.replace("#if STGATILOV_USEGATHER &&", "#if defined(STGATILOV_USEGATHER) && STGATILOV_USEGATHER &&")
    return source


def build(source_zip, out):
    out = Path(out)
    out.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(source_zip) as src, ZipFile(out, "w", ZIP_DEFLATED) as dst:
        for name in src.namelist():
            if name.endswith(("/", ".geom.glsl")):
                continue
            dst.writestr(name, adapt(name, src.read(name).decode()).encode())


if __name__ == "__main__":
    build(*sys.argv[1:])
