#!/usr/bin/env bash
set -euo pipefail

# As of cel-spec v0.27.0, the conformance test protos live in a separate
# repository (cel-expr/cel-conformance), but they share the cel/ package root
# with the protos from cel-spec, so both trees are compiled together.
PROTO_ROOTS=("$SRC_DIR/proto" "$SRC_DIR/cel-conformance/proto")
OUT_DIR="$SRC_DIR/out"

# Collect all .proto files relative to their respective proto roots.
PROTO_FILES=()
PROTO_PATH_ARGS=()
for proto_root in "${PROTO_ROOTS[@]}"; do
  PROTO_PATH_ARGS+=("--proto_path=$proto_root")
  while IFS= read -r -d '' f; do
    PROTO_FILES+=("${f#"$proto_root/"}")
  done < <(find "$proto_root" -name '*.proto' -print0)
done

# Generate Python protobuf stubs.
mkdir -p "$OUT_DIR"
protoc \
  "${PROTO_PATH_ARGS[@]}" \
  --proto_path="$PREFIX/include" \
  --python_out="$OUT_DIR" \
  "${PROTO_FILES[@]}"

# Rename the top-level package from cel to cel_spec_proto_python.
mv "$OUT_DIR/cel" "$OUT_DIR/cel_spec_proto_python"

# Rewrite Python imports in generated stubs to use the new package name.
find "$OUT_DIR" -name '*_pb2.py' -print0 | while IFS= read -r -d '' f; do
  sed 's/from cel\./from cel_spec_proto_python./g;s/import cel\./import cel_spec_proto_python./g' "$f" > "$f.tmp"
  mv "$f.tmp" "$f"
done

# Create __init__.py files for every package directory.
find "$OUT_DIR" -type d -print0 | while IFS= read -r -d '' dir; do
  touch "$dir/__init__.py"
done

# Build a minimal Python package from the generated stubs.
cat > "$SRC_DIR/pyproject.toml" << PYPROJECT
[build-system]
requires = ["setuptools"]
build-backend = "setuptools.build_meta"

[project]
name = "cel-spec-proto-python"
version = "$PKG_VERSION"
requires-python = ">=3.10"
dependencies = ["protobuf>=5"]

[tool.setuptools.packages.find]
where = ["out"]
PYPROJECT

"$PYTHON" -m pip install "$SRC_DIR" -vv --no-deps --no-build-isolation
