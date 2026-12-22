#!/bin/sh

set -e

# Add path for wanted dependencies
for l in \
    assimp \
    bullet \
    ffmpeg \
    fltk \
    freetype \
    harfbuzz \
    jpeg \
    mimalloc \
    ode \
    openal \
    openssl \
    opus \
    png \
    python \
    swresample \
    swscale \
    tiff \
    vorbis \
    wx \
    zlib
do
    export ADDITIONAL_OPTIONS=--$l-incdir\ $PREFIX/include\ $ADDITIONAL_OPTIONS
    export ADDITIONAL_OPTIONS=--$l-libdir\ $PREFIX/lib\ $ADDITIONAL_OPTIONS
done
# Special treatment for eigen
export ADDITIONAL_OPTIONS=--eigen-incdir\ $PREFIX/include/eigen3\ $ADDITIONAL_OPTIONS
# Exclude unwanted dependencies
for l in \
    egl \
    gles \
    gles2 \
    opencv
do
    export ADDITIONAL_OPTIONS=--no-$l\ $ADDITIONAL_OPTIONS
done
# Exclude dependencies missing on conda
for l in \
    artoolkit \
    fcollada \
    fftw \
    fmodex \
    gtk2 \
    nvidiacg \
    rocket \
    squish \
    vrpn
do
    export ADDITIONAL_OPTIONS=--no-$l\ $ADDITIONAL_OPTIONS
done

if [[ "$target_platform" == osx-* ]]; then
  # We can't use OSX_SDK_DIR env var anymore as it seems not set at this point since around macOS SDK 11.0
  export PANDA3D_OSX_SDK_DIR=$CONDA_BUILD_SYSROOT/..
  echo "PANDA3D_OSX_SDK_DIR env var set to: $PANDA3D_OSX_SDK_DIR"
fi

# When cross-compiling, we must first compile panda3d specific build tools on host and make
# them available for target build then
if [[ "${CONDA_BUILD_CROSS_COMPILATION:-}" == 1 && "${CMAKE_CROSSCOMPILING_EMULATOR:-}" == "" ]]; then
(
  export CC=$CC_FOR_BUILD
  export CXX=$CXX_FOR_BUILD
  export LDFLAGS=${LDFLAGS//$PREFIX/$BUILD_PREFIX}
  export CFLAGS=${CFLAGS//$PREFIX/$BUILD_PREFIX}
  export CXXFLAGS=${CXXFLAGS//$PREFIX/$BUILD_PREFIX}

  # Just build build tools on host (interrogate, pzip, etc...)
  # Maybe some other modules could be disabled from this build
  $BUILD_PREFIX/bin/python makepanda/makepanda.py \
      --threads=$CPU_COUNT \
      --outputdir=build_minimal \
      --use-zlib --zlib-incdir $BUILD_PREFIX/include --zlib-libdir $BUILD_PREFIX/lib \
      --use-egg \
      --no-assimp \
      --no-artoolkit \
      --no-bullet \
      --no-eigen \
      --no-egl \
      --no-artoolkit \
      --no-fcollada \
      --no-ffmpeg \
      --no-fftw \
      --no-fltk \
      --no-fmodex \
      --no-freetype \
      --no-gl \
      --no-gles \
      --no-gles2 \
      --no-gtk2 \
      --no-harfbuzz \
      --no-jpeg \
      --no-mimalloc \
      --no-nvidiacg \
      --no-ode \
      --no-openal \
      --no-opencv \
      --no-openssl \
      --no-opus \
      --no-png \
      --no-python \
      --no-rocket \
      --no-squish \
      --no-swresample \
      --no-swscale \
      --no-tiff \
      --no-vorbis \
      --no-vrpn \
      --no-wx \
      --no-x11 \
      --verbose
)
  # These env vars will be used by makepanda on target to use host build
  # tools on cross compile
  export PANDA3D_INTERROGATE=$PWD/build_minimal/bin/interrogate
  export PANDA3D_INTERROGATE_MODULE=$PWD/build_minimal/bin/interrogate_module
  export PANDA3D_PZIP=$PWD/build_minimal/bin/pzip
  export PANDA3D_FLT2EGG=$PWD/build_minimal/bin/flt2egg

  # On linux cross-compilation we also need to set manually the rpath of
  # host built tools...
  if [[ "$target_platform" == "linux-aarch64" ]]; then
    patchelf --set-rpath "\$ORIGIN/../lib:$BUILD_PREFIX/lib" $PANDA3D_INTERROGATE
    patchelf --set-rpath "\$ORIGIN/../lib:$BUILD_PREFIX/lib" $PANDA3D_INTERROGATE_MODULE
    patchelf --set-rpath "\$ORIGIN/../lib:$BUILD_PREFIX/lib" $PANDA3D_PZIP
    patchelf --set-rpath "\$ORIGIN/../lib:$BUILD_PREFIX/lib" $PANDA3D_FLT2EGG
  fi

  if [[ "$target_platform" == "osx-arm64" ]]; then
    export ADDITIONAL_OPTIONS=--arch\ arm64\ $ADDITIONAL_OPTIONS
  elif [[ "$target_platform" == "linux-aarch64" ]]; then
    export ADDITIONAL_OPTIONS=--arch\ aarch64\ $ADDITIONAL_OPTIONS
  fi
fi

echo "===================================="
echo "Starting makepanda for target"
echo "ADDITIONAL_OPTIONS = $ADDITIONAL_OPTIONS"
echo "===================================="
# Build panda using special panda3d tool
$BUILD_PREFIX/bin/python makepanda/makepanda.py \
    --threads=$CPU_COUNT \
    --outputdir=build \
    --everything \
    --verbose \
    $ADDITIONAL_OPTIONS

# Manual installation of other elements
cd build

# Fix install-name on darwin
if [[ "$target_platform" == osx-* ]]; then
  for file in lib/*.dylib bin/* panda3d/*.so direct/*.so; do
    # Unversioned dylibs are symlinks to the versioned ones: do not process them,
    # as it would set the unversioned install name on the versioned dylib
    if [[ -L $file ]]; then
      continue
    fi
    if [[ $file == *".dylib" ]]; then
      install_name_tool -id @rpath/$(basename "$file") $file
    fi
    otool -L $file | tail -n +2 | tr -d '\t' | cut -d ' ' -f 1 > tmp_otool.txt
    while read linked; do
      if [[ $linked == "@loader_path/../lib"* ]]; then
        new_linked=$(echo "$linked" | sed "s/@loader_path\/..\/lib/@rpath/")
        install_name_tool -change $linked $new_linked $file
      fi
    done < tmp_otool.txt
  done
fi

# Install site-packages
cp -r panda3d $SP_DIR
cp -r direct $SP_DIR

# Install bin
cp -r bin/* $PREFIX/bin

# Install lib
# Symlinks must be preserved: if unversioned libs are installed as copies, both
# copies get loaded at runtime on macOS (see issue #90).
# -R is required for -P to be honored by non-GNU cp
mkdir $PREFIX/lib || true
for file in lib/*.*; do
  if [ -f "$file" ]; then
    cp -R -P "$file"                 $PREFIX/lib
  fi
done

# Install etc
# Etc that are created by installpanda.py and not yet manually handled
# - etc/ld.so.conf.d/panda3d.conf
mkdir $PREFIX/etc || true
mkdir $PREFIX/etc/panda3d
cp -r etc/*                          $PREFIX/etc/panda3d

# Install headers
mkdir $PREFIX/include || true
mkdir $PREFIX/include/panda3d
cp -r include/*                      $PREFIX/include/panda3d

# Install share
# Shares that are created by installpanda.py and not yet manually handled
# - share/application-registry/panda3d.applications
# - share/applications/pview.desktop
# - share/mime/packages/panda3d.xml
# - share/mime-info/panda3d.keys
# - share/mime-info/panda3d.mime
mkdir $PREFIX/share/panda3d
rsync -a models                      $PREFIX/share/panda3d
rsync -a pandac                      $PREFIX/share/panda3d
rsync -a plugins                     $PREFIX/share/panda3d
rsync -a ../samples                  $PREFIX/share/panda3d
cp ReleaseNotes                      $PREFIX/share/panda3d
cp LICENSE                           $PREFIX/share/panda3d

# Set PANDA_PRC_DIR on environment activation.
mkdir -p "${PREFIX}/etc/conda/env_vars.d"
cat > "${PREFIX}/etc/conda/env_vars.d/${PKG_NAME}.json" << EOF
{
  "PANDA_PRC_DIR": "${PREFIX}/etc/panda3d"
}
EOF

# Remove build dir
cd ..
rm -rf build
if [[ "${CONDA_BUILD_CROSS_COMPILATION:-}" == 1 && "${CMAKE_CROSSCOMPILING_EMULATOR:-}" == "" ]]; then
  rm -rf build_minimal
fi