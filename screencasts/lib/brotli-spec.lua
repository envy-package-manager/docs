-- @envy schema "1"
IDENTITY = "local.brotli@r0"
EXPORTABLE = true

OPTIONS = { version = { required = true } }

local hashes = {
  ["1.1.0"] = "e720a6ca29428b803f4ad165371771f5398faba397edf6778837a18599ea13ff",
}

FETCH = function(tmp_dir, opts)
  return {
    source = "https://github.com/google/brotli/archive/refs/tags/v" ..
        opts.version .. ".tar.gz",
    sha256 = hashes[opts.version],
  }
end

STAGE = { strip = 1 }

-- Google publishes no brotli binaries, so this builds one. Naming cmake and
-- ninja as products installs them ahead of BUILD and lets its script name them
-- as {{cmake}} and {{ninja}}. CMAKE_MAKE_PROGRAM takes ninja's path, so the
-- build records the pinned ninja rather than whatever PATH holds.
DEPENDENCIES = { { product = "cmake" }, { product = "ninja" } }

BUILD = function(install_dir)
  return "{{cmake}} -G Ninja -S . -B out -DCMAKE_BUILD_TYPE=Release" ..
      " -DCMAKE_MAKE_PROGRAM={{ninja}} -DCMAKE_INSTALL_PREFIX=" .. install_dir .. "\n" ..
      "{{ninja}} -C out\n"
end

INSTALL = "{{ninja}} -C out install"

PRODUCTS = { brotli = "bin/brotli" .. envy.EXE_EXT }
