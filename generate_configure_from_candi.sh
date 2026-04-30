#!/usr/bin/env bash
set -euo pipefail

usage()
{
  cat <<'EOF'
Usage:
  ./generate_configure_from_candi.sh \
    --candi-configure /path/to/candi_configure \
    --root /path/to/dealii-candi \
    --source-dir /path/to/source \
    --install-dir /path/to/install \
    --build-dir /path/to/build \
    --output /path/to/new_configure.sh

Example:
  ./generate_configure_from_candi.sh \
    --candi-configure /home/tiannh/dealii/dealii-candi-9.7.0/tmp/build/deal.II-v9.7.0/candi_configure \
    --root /home/tiannh/dealii/dealii-candi-9.7.0 \
    --source-dir /home/tiannh/dealii/dealii-candi-9.7.0/dealii-git \
    --install-dir /home/tiannh/dealii/dealii-candi-9.7.0/dealii-newest \
    --build-dir /home/tiannh/dealii/dealii-candi-9.7.0/dealii-git/build \
    --output /home/tiannh/dealii/dealii-candi-9.7.0/dealii-git/build/configure_dealii_newest.sh
EOF
}

quote_sh()
{
  printf "%s" "$1" | sed "s/'/'\\\\''/g; s/^/'/; s/$/'/"
}

CANDI_CONFIGURE=""
ROOT=""
SOURCE_DIR=""
INSTALL_DIR=""
BUILD_DIR=""
OUTPUT=""

while [ "$#" -gt 0 ]; do
  case "$1" in
    --candi-configure)
      CANDI_CONFIGURE="${2:?missing value for --candi-configure}"
      shift 2
      ;;
    --root)
      ROOT="${2:?missing value for --root}"
      shift 2
      ;;
    --source-dir)
      SOURCE_DIR="${2:?missing value for --source-dir}"
      shift 2
      ;;
    --install-dir)
      INSTALL_DIR="${2:?missing value for --install-dir}"
      shift 2
      ;;
    --build-dir)
      BUILD_DIR="${2:?missing value for --build-dir}"
      shift 2
      ;;
    --output)
      OUTPUT="${2:?missing value for --output}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

for name in CANDI_CONFIGURE ROOT SOURCE_DIR INSTALL_DIR BUILD_DIR OUTPUT; do
  if [ -z "${!name}" ]; then
    echo "Missing required argument: ${name}" >&2
    usage >&2
    exit 2
  fi
done

if [ ! -f "${CANDI_CONFIGURE}" ]; then
  echo "candi_configure does not exist: ${CANDI_CONFIGURE}" >&2
  exit 1
fi

cmake_line="$(awk '/^cmake[[:space:]]/ { line=$0 } END { print line }' "${CANDI_CONFIGURE}")"

if [ -z "${cmake_line}" ]; then
  echo "Could not find a final 'cmake ...' command in ${CANDI_CONFIGURE}" >&2
  exit 1
fi

cmake_line="${cmake_line#cmake }"
cmake_line="$(printf "%s" "${cmake_line}" | sed -E \
  -e 's#[[:space:]]+-DCMAKE_INSTALL_PREFIX=[^[:space:]]+##g' \
  -e 's#[[:space:]]+/[^[:space:]]+$##')"

if printf "%s" "${cmake_line}" | grep -q -- "-D DEAL_II_WITH_HDF5:BOOL=ON"; then
  if ! printf "%s" "${cmake_line}" | grep -q -- "-D HDF5_DIR="; then
    hdf5_dir="$(awk -F'"' '/^declare -x HDF5_DIR=/ { print $2; exit }' "${CANDI_CONFIGURE}")"
    if [ -n "${hdf5_dir}" ]; then
      cmake_line="${cmake_line} -D HDF5_DIR=${hdf5_dir}"
    fi
  fi
fi

if ! printf "%s" "${cmake_line}" | grep -q -- "-D DEAL_II_WITH_GSL"; then
  cmake_line="${cmake_line} -D DEAL_II_WITH_GSL:BOOL=OFF"
fi

mkdir -p "$(dirname "${OUTPUT}")"

cat > "${OUTPUT}" <<EOF
#!/usr/bin/env bash
set -euo pipefail

ROOT=$(quote_sh "${ROOT}")
SOURCE_DIR=$(quote_sh "${SOURCE_DIR}")
INSTALL_DIR=$(quote_sh "${INSTALL_DIR}")
BUILD_DIR=$(quote_sh "${BUILD_DIR}")
CMAKE="\${ROOT}/cmake-3.26.4-linux-x86_64/bin/cmake"

mkdir -p "\${BUILD_DIR}"
cd "\${BUILD_DIR}"

"\${CMAKE}" \\
EOF

printf "%s\n" "${cmake_line}" | sed -E 's/[[:space:]]+-D /\n  -D /g' | while IFS= read -r arg; do
  [ -z "${arg}" ] && continue
  printf "  %s \\\\\n" "${arg}" >> "${OUTPUT}"
done

cat >> "${OUTPUT}" <<'EOF'
  -D CMAKE_INSTALL_PREFIX="${INSTALL_DIR}" \
  "${SOURCE_DIR}"
EOF

chmod +x "${OUTPUT}"
echo "Generated: ${OUTPUT}"
