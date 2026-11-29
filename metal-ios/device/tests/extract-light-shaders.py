"""Build the pixel probe with the exact shipping shader text and shadow camera."""
import re
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
pieces = []
for name in ("kShaderPreambleLights", "kSceneVertexShader", "kSceneFragmentShader",
             "kShadowVertex", "kShadowFragment"):
    match = re.search(r"^const char " + name + r'\[\] =\n.*?";$', source, re.M | re.S)
    if not match:
        raise ValueError("Shader missing from prepared engine: " + name)
    pieces.append(match.group(0))
matrix = re.search(r"^void face_matrix\(.*?^\}", source, re.M | re.S)
if not matrix:
    raise ValueError("Shadow face camera not found")
pieces.append(matrix.group(0))
Path(sys.argv[2]).write_text("\n\n".join(pieces) + "\n")
