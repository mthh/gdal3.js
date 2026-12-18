GDAL_VERSION = 3.13.4
SPATIALITE_VERSION = 5.1.0
SQLITE_VERSION = 3450100
GEOS_VERSION = 3.12.1
PROJ_VERSION = 9.3.1
ZLIB_VERSION = 1.3.2
ZSTD_VERSION = 1.5.7
EXPAT_VERSION = 2.6.0
ICONV_VERSION = 1.17
ARROW_VERSION = 26.0.1

SQLITE_URL = "https://www.sqlite.org/2024/sqlite-autoconf-$(SQLITE_VERSION).tar.gz"
PROJ_URL = "http://download.osgeo.org/proj/proj-$(PROJ_VERSION).tar.gz"
GEOS_URL = "http://download.osgeo.org/geos/geos-$(GEOS_VERSION).tar.bz2"
SPATIALITE_URL = "http://www.gaia-gis.it/gaia-sins/libspatialite-sources/libspatialite-$(SPATIALITE_VERSION).tar.gz"
ZLIB_URL = "https://github.com/madler/zlib/releases/download/v$(ZLIB_VERSION)/zlib-$(ZLIB_VERSION).tar.gz"
GDAL_URL = "https://github.com/OSGeo/gdal/releases/download/v$(GDAL_VERSION)/gdal-$(GDAL_VERSION).tar.gz"
ZSTD_URL = "https://github.com/facebook/zstd/releases/download/v$(ZSTD_VERSION)/zstd-$(ZSTD_VERSION).tar.gz"
EXPAT_URL = "https://github.com/libexpat/libexpat/releases/download/R_$(subst .,_,$(EXPAT_VERSION))/expat-${EXPAT_VERSION}.tar.gz"
ICONV_URL = "https://ftp.gnu.org/pub/gnu/libiconv/libiconv-${ICONV_VERSION}.tar.gz"
ARROW_URL = "https://github.com/apache/arrow/archive/refs/tags/apache-arrow-$(ARROW_VERSION).tar.gz"

PWD = $(shell pwd)
SRC_DIR = build/native/src
SRC_DIR_FULL = $(PWD)/$(SRC_DIR)
ROOT_DIR = $(PWD)/build/native/usr
DIST_DIR = $(PWD)/build/package
PREFIX = --prefix=$(ROOT_DIR)
PREFIX_CMAKE = "-DCMAKE_INSTALL_PREFIX=$(ROOT_DIR)"

ifeq ($(type), debug)
TYPE_FLAGS = -g4 -O0
else
TYPE_FLAGS = -O3
endif

# EMCC_CFLAGS = -g4 -O0 -fexceptions -DRENAME_INTERNAL_LIBTIFF_SYMBOLS
EMCC_CFLAGS = $(TYPE_FLAGS) -fexceptions -DRENAME_INTERNAL_LIBTIFF_SYMBOLS -s ERROR_ON_UNDEFINED_SYMBOLS=0
EMMAKE ?= EMCC_CFLAGS="$(EMCC_CFLAGS)" emmake
EMCMAKE ?= emcmake
EMCC ?= CFLAGS="$(EMCC_CFLAGS)" emcc
EMCONFIGURE ?= CXXFLAGS="$(EMCC_CFLAGS)" CFLAGS="$(EMCC_CFLAGS)" emconfigure

include GDAL_EMCC_FLAGS.mk


########
# GDAL #
########
# Vector-only build: every optional raster driver is disabled.
# MEM is always built by GDAL. VRT stays registered: its code is compiled
# anyway because gdalwarp/gdalbuildvrt rely on it.
# Vector (OGR) drivers keep their default (all those whose dependencies are met).
GDAL_DRIVER_FLAGS = \
	-DGDAL_BUILD_OPTIONAL_DRIVERS=OFF \
	-DGDAL_ENABLE_DRIVER_VRT=ON \
	-DGDAL_ENABLE_DRIVER_GTIFF=OFF \
	-DGDAL_USE_TIFF=OFF -DGDAL_USE_TIFF_INTERNAL=OFF \
	-DGDAL_USE_GEOTIFF=OFF -DGDAL_USE_GEOTIFF_INTERNAL=OFF \
	-DGDAL_USE_JPEG=OFF -DGDAL_USE_JPEG_INTERNAL=OFF \
	-DGDAL_USE_PNG=OFF -DGDAL_USE_PNG_INTERNAL=OFF \
	-DGDAL_USE_GIF=OFF -DGDAL_USE_GIF_INTERNAL=OFF \
	-DGDAL_USE_LERC=OFF -DGDAL_USE_LERC_INTERNAL=OFF \
	-DGDAL_USE_WEBP=OFF

GDAL_SRC = $(SRC_DIR)/gdal-$(GDAL_VERSION)

gdal3.js: $(DIST_DIR)/gdal3WebAssembly.js
gdal: $(ROOT_DIR)/lib/libgdal.a

$(DIST_DIR)/gdal3WebAssembly.js: $(ROOT_DIR)/lib/libgdal.a
	mkdir -p $(DIST_DIR); \
	cd $(DIST_DIR); \
	EMCC_CORES=4 $(EMCC) $(ROOT_DIR)/lib/libgdal.a \
		$(ROOT_DIR)/lib/libproj.a $(ROOT_DIR)/lib/libsqlite3.a $(ROOT_DIR)/lib/libz.a $(ROOT_DIR)/lib/libspatialite.a \
		$(ROOT_DIR)/lib/libgeos.a $(ROOT_DIR)/lib/libgeos_c.a \
		$(ROOT_DIR)/lib/libexpat.a $(ROOT_DIR)/lib/libzstd.a \
		$(ROOT_DIR)/lib/libparquet.a $(ROOT_DIR)/lib/libarrow.a $(ROOT_DIR)/lib/libarrow_bundled_dependencies.a \
        $(ROOT_DIR)/lib/libiconv.a \
		-o $@ $(GDAL_EMCC_FLAGS) \
		--preload-file $(ROOT_DIR)/share/gdal@/usr/share/gdal \
		--preload-file $(ROOT_DIR)/share/proj@/usr/share/proj;

$(ROOT_DIR)/lib/libgdal.a: $(GDAL_SRC)/build/Makefile
	cd $(GDAL_SRC)/build; \
	$(EMMAKE) make -j4 install;

$(GDAL_SRC)/build/Makefile: $(ROOT_DIR)/lib/libsqlite3.a $(ROOT_DIR)/lib/libproj.a $(ROOT_DIR)/lib/libzstd.a $(ROOT_DIR)/lib/libexpat.a $(ROOT_DIR)/lib/libspatialite.a $(ROOT_DIR)/lib/libiconv.a $(ROOT_DIR)/lib/libparquet.a $(ROOT_DIR)/include/linux/fs.h $(GDAL_SRC)/CMakeLists.txt
	cd $(GDAL_SRC); \
	sed -i 's/ iconv_open/ libiconv_open/g' ./port/cpl_recode_iconv.cpp; \
    sed -i 's/        iconv/        libiconv/g' ./port/cpl_recode_iconv.cpp; \
    sed -i 's/#include <iconv.h>/# include <iconv.h>\nextern "C" {\n    extern __attribute__((__visibility__("default"))) iconv_t libiconv_open (const char* tocode, const char* fromcode);\n    extern __attribute__((__visibility__("default"))) size_t libiconv (iconv_t cd,  char* * inbuf, size_t *inbytesleft, char* * outbuf, size_t *outbytesleft);\n}/g' ./port/cpl_recode_iconv.cpp; \
	find $(ROOT_DIR)/lib/cmake -mindepth 1 -maxdepth 1 ! -name Arrow ! -name Parquet -exec rm -rf {} +; \
	mkdir build; \
	cd build; \
	$(EMCMAKE) cmake .. $(PREFIX_CMAKE) -DBUILD_SHARED_LIBS=OFF -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_APPS=OFF \
        $(GDAL_DRIVER_FLAGS) \
        -DOGR_ENABLE_DRIVER_GPSBABEL=OFF \
        -DCMAKE_PREFIX_PATH=$(ROOT_DIR) -DCMAKE_FIND_ROOT_PATH=$(ROOT_DIR) \
        -DGDAL_USE_HDF5=OFF -DGDAL_USE_HDFS=OFF -DACCEPT_MISSING_SQLITE3_MUTEX_ALLOC=ON \
        -DSQLite3_INCLUDE_DIR=$(ROOT_DIR)/include -DSQLite3_LIBRARY=$(ROOT_DIR)/lib/libsqlite3.a \
        -DPROJ_INCLUDE_DIR=$(ROOT_DIR)/include -DPROJ_LIBRARY_RELEASE=$(ROOT_DIR)/lib/libproj.a \
        -DGDAL_USE_ZSTD=ON -DZSTD_INCLUDE_DIR=$(ROOT_DIR)/include -DZSTD_LIBRARY=$(ROOT_DIR)/lib/libzstd.a \
        -DZLIB_INCLUDE_DIR=$(ROOT_DIR)/include -DZLIB_LIBRARY_RELEASE=$(ROOT_DIR)/lib/libz.a \
        -DSPATIALITE_INCLUDE_DIR=$(ROOT_DIR)/include -DSPATIALITE_LIBRARY=$(ROOT_DIR)/lib/libspatialite.a \
        -DGEOS_INCLUDE_DIR=$(ROOT_DIR)/include -DGEOS_LIBRARY=$(ROOT_DIR)/lib/libgeos.a \
        -DEXPAT_INCLUDE_DIR=$(ROOT_DIR)/include -DEXPAT_LIBRARY=$(ROOT_DIR)/lib/libexpat.a \
        -DIconv_INCLUDE_DIR=$(ROOT_DIR)/include -DIconv_LIBRARY=$(ROOT_DIR)/lib/libiconv.a \
        -DGDAL_USE_ARROW=ON -DGDAL_USE_PARQUET=ON -DARROW_USE_STATIC_LIBRARIES=ON \
        -DGDAL_USE_ARROWDATASET=OFF -DGDAL_USE_ARROWCOMPUTE=OFF \
        -DArrow_DIR=$(ROOT_DIR)/lib/cmake/Arrow -DParquet_DIR=$(ROOT_DIR)/lib/cmake/Parquet \
        -DZSTD_ROOT=$(ROOT_DIR) -DZLIB_ROOT=$(ROOT_DIR);

$(ROOT_DIR)/include/linux/fs.h:
	mkdir -p $(ROOT_DIR)/include/linux; \
	touch $(ROOT_DIR)/include/linux/fs.h;

$(GDAL_SRC)/CMakeLists.txt:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(GDAL_URL); \
	tar -xf gdal-$(GDAL_VERSION).tar.gz;

#################
# ARROW/PARQUET #
#################
# Apache Arrow C++ with the Parquet library, needed by GDAL's (Geo)Parquet
# driver (and the Arrow IPC / Feather driver). Options follow Arrow's own
# "features-emscripten" CMake preset, trimmed to what GDAL needs.
# zlib and zstd come from this Makefile (SYSTEM) so they are not linked twice;
# the other codecs (snappy, lz4) and Thrift/Boost are downloaded and built by
# Arrow itself (BUNDLED) into libarrow_bundled_dependencies.a.
ARROW_SRC = $(SRC_DIR)/arrow-apache-arrow-$(ARROW_VERSION)

arrow: $(ROOT_DIR)/lib/libparquet.a

$(ROOT_DIR)/lib/libparquet.a: $(ARROW_SRC)/cpp/_build/build.ninja
	cd $(ARROW_SRC)/cpp/_build; \
	EMCC_CFLAGS="-fexceptions" emmake ninja -j4 install;

$(ARROW_SRC)/cpp/_build/build.ninja: $(ROOT_DIR)/lib/libz.a $(ROOT_DIR)/lib/libzstd.a $(ARROW_SRC)/cpp/CMakeLists.txt
	mkdir -p $(ARROW_SRC)/cpp/_build; \
	cd $(ARROW_SRC)/cpp/_build; \
	$(EMCMAKE) cmake .. -G Ninja $(PREFIX_CMAKE) -DCMAKE_BUILD_TYPE=Release \
		-DCMAKE_PREFIX_PATH=$(ROOT_DIR) -DCMAKE_FIND_ROOT_PATH=$(ROOT_DIR) \
		-DCMAKE_C_BYTE_ORDER=LITTLE_ENDIAN \
		-DARROW_BUILD_STATIC=ON -DARROW_BUILD_SHARED=OFF \
		-DARROW_DEPENDENCY_SOURCE=BUNDLED -DARROW_DEPENDENCY_USE_SHARED=OFF \
		-DARROW_ENABLE_THREADING=OFF -DARROW_JEMALLOC=OFF -DARROW_MIMALLOC=OFF \
		-DARROW_SIMD_LEVEL=NONE -DARROW_RUNTIME_SIMD_LEVEL=NONE \
		-DARROW_PARQUET=ON -DARROW_IPC=ON -DARROW_FILESYSTEM=ON \
		-DARROW_ACERO=OFF -DARROW_COMPUTE=OFF -DARROW_DATASET=OFF \
		-DARROW_CSV=OFF -DARROW_JSON=OFF -DARROW_ORC=OFF -DARROW_SUBSTRAIT=OFF \
		-DARROW_FLIGHT=OFF -DARROW_S3=OFF -DARROW_GCS=OFF -DARROW_AZURE=OFF -DARROW_HDFS=OFF \
		-DARROW_WITH_SNAPPY=ON -DARROW_WITH_LZ4=ON -DARROW_WITH_ZSTD=ON -DARROW_WITH_ZLIB=ON \
		-DARROW_WITH_BROTLI=OFF -DARROW_WITH_BZ2=OFF \
		-DARROW_WITH_UTF8PROC=OFF -DARROW_WITH_RE2=OFF -DARROW_WITH_OPENTELEMETRY=OFF \
		-Dzstd_SOURCE=SYSTEM -DZSTD_ROOT=$(ROOT_DIR) -DARROW_ZSTD_USE_SHARED=OFF \
		-DZLIB_SOURCE=SYSTEM -DZLIB_ROOT=$(ROOT_DIR) \
		-DPARQUET_REQUIRE_ENCRYPTION=OFF -DPARQUET_BUILD_EXECUTABLES=OFF -DPARQUET_BUILD_EXAMPLES=OFF \
		-DARROW_BUILD_TESTS=OFF -DARROW_BUILD_BENCHMARKS=OFF -DARROW_BUILD_UTILITIES=OFF -DARROW_BUILD_EXAMPLES=OFF;

$(ARROW_SRC)/cpp/CMakeLists.txt:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc -O apache-arrow-$(ARROW_VERSION).tar.gz $(ARROW_URL); \
	tar -xf apache-arrow-$(ARROW_VERSION).tar.gz;

##############
# SPATIALITE #
##############
SPATIALITE_SRC = $(SRC_DIR)/libspatialite-$(SPATIALITE_VERSION)

spatialite: $(ROOT_DIR)/lib/libspatialite.a

$(ROOT_DIR)/lib/libspatialite.a: $(SPATIALITE_SRC)/Makefile
	cd $(SPATIALITE_SRC); \
	$(EMMAKE) make install;

$(SPATIALITE_SRC)/Makefile: $(ROOT_DIR)/lib/libsqlite3.a $(ROOT_DIR)/lib/libproj.a $(ROOT_DIR)/lib/libz.a $(ROOT_DIR)/lib/libgeos.a $(SPATIALITE_SRC)/configure
	cd $(SPATIALITE_SRC); \
	$(EMCONFIGURE) ./configure $(PREFIX) --enable-shared=no \
	CFLAGS="-I$(ROOT_DIR)/include -ULOADABLE_EXTENSION" \
	CPPFLAGS="-I$(ROOT_DIR)/include" \
	LDFLAGS="-L$(ROOT_DIR)/lib" \
	SQLITE3_CFLAGS="-I$(ROOT_DIR)/include" \
	SQLITE3_LIBS="-L$(ROOT_DIR)/lib" \
	--with-geosconfig="$(ROOT_DIR)/bin/geos-config" \
	--enable-geosadvanced=yes \
    --enable-geopackage=yes \
    --enable-examples=no \
    --enable-minizip=no \
    --enable-libxml2=no \
	--disable-rttopo \
    --enable-freexl=no;

$(SPATIALITE_SRC)/configure:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(SPATIALITE_URL); \
	tar -xf libspatialite-$(SPATIALITE_VERSION).tar.gz;

########
# GEOS #
########

GEOS_SRC = $(SRC_DIR)/geos-$(GEOS_VERSION)

geos: $(ROOT_DIR)/lib/libgeos.a

$(ROOT_DIR)/lib/libgeos.a: $(GEOS_SRC)/build/Makefile
	cd $(GEOS_SRC)/build; \
	$(EMMAKE) make -j4 install;

$(GEOS_SRC)/build/Makefile: $(GEOS_SRC)/CMakeLists.txt
	cd $(GEOS_SRC); \
    mkdir build; \
	cd build; \
	$(EMCMAKE) cmake .. $(PREFIX_CMAKE) -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTING=OFF;

$(GEOS_SRC)/CMakeLists.txt:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(GEOS_URL); \
	tar -xf geos-$(GEOS_VERSION).tar.bz2;


########
# PROJ #
########
PROJ_SRC = $(SRC_DIR)/proj-$(PROJ_VERSION)

proj: $(ROOT_DIR)/lib/libproj.a

$(ROOT_DIR)/lib/libproj.a: $(PROJ_SRC)/Makefile
	cd $(PROJ_SRC); \
	$(EMMAKE) make install;

$(PROJ_SRC)/Makefile: $(ROOT_DIR)/lib/libsqlite3.a $(PROJ_SRC)/CMakeLists.txt
	cd $(PROJ_SRC); \
	$(EMCMAKE) cmake . $(PREFIX_CMAKE)  \
    -DSQLITE3_INCLUDE_DIR=${ROOT_DIR}/include \
    -DSQLITE3_LIBRARY=${ROOT_DIR}/lib/libsqlite3.a \
    -DENABLE_TIFF=OFF \
    -DENABLE_CURL=OFF \
    -DBUILD_TESTING=OFF \
    -DBUILD_SHARED_LIBS=OFF \
    -DBUILD_APPS=OFF;


$(PROJ_SRC)/CMakeLists.txt:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(PROJ_URL); \
	tar -xf proj-$(PROJ_VERSION).tar.gz;

###########
# SQLITE3 #
###########
SQLITE3_SRC = $(SRC_DIR)/sqlite-autoconf-$(SQLITE_VERSION)

sqlite3: $(ROOT_DIR)/lib/libsqlite3.a

$(ROOT_DIR)/lib/libsqlite3.a: $(SQLITE3_SRC)/Makefile
	cd $(SQLITE3_SRC); \
	$(EMMAKE) make install;

$(SQLITE3_SRC)/Makefile: $(ROOT_DIR)/lib/libz.a $(SQLITE3_SRC)/configure
	cd $(SQLITE3_SRC); \
	$(EMCONFIGURE) ./configure $(PREFIX) --enable-shared=no \
	CFLAGS="-I$(ROOT_DIR)/include -DSQLITE_DISABLE_LFS -DSQLITE_ENABLE_FTS3 -DSQLITE_ENABLE_FTS3_PARENTHESIS -DSQLITE_ENABLE_JSON1 -DSQLITE_THREADSAFE=0 -DSQLITE_ENABLE_NORMALIZE" \
	CPPFLAGS="-I$(ROOT_DIR)/include" \
	LDFLAGS="-L$(ROOT_DIR)/lib";

$(SQLITE3_SRC)/configure:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(SQLITE_URL); \
	tar -xf sqlite-autoconf-$(SQLITE_VERSION).tar.gz;



###########
# ZSTD #
###########
ZSTD_SRC = $(SRC_DIR)/zstd-$(ZSTD_VERSION)

zstd: $(ROOT_DIR)/lib/libzstd.a

$(ROOT_DIR)/lib/libzstd.a: $(ZSTD_SRC)/build/cmake/_build/Makefile
	cd $(ZSTD_SRC)/build/cmake/_build; \
	$(EMMAKE) make -j4 install;

$(ZSTD_SRC)/build/cmake/_build/Makefile: $(ZSTD_SRC)/build/cmake/CMakeLists.txt
	cd $(ZSTD_SRC)/build/cmake; \
	mkdir -p _build; \
	cd _build; \
	$(EMCMAKE) cmake .. $(PREFIX_CMAKE) -DCMAKE_BUILD_TYPE=Release \
		-DZSTD_BUILD_SHARED=OFF -DZSTD_BUILD_STATIC=ON \
		-DZSTD_BUILD_PROGRAMS=OFF -DZSTD_BUILD_TESTS=OFF \
		-DZSTD_LEGACY_SUPPORT=OFF -DZSTD_MULTITHREAD_SUPPORT=OFF \
		-DZSTD_DISABLE_ASM=ON;

$(ZSTD_SRC)/build/cmake/CMakeLists.txt:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(ZSTD_URL); \
	tar -xf zstd-$(ZSTD_VERSION).tar.gz;



###########
# EXPAT #
###########
EXPAT_SRC = $(SRC_DIR)/expat-$(EXPAT_VERSION)

expat: $(ROOT_DIR)/lib/libexpat.a

$(ROOT_DIR)/lib/libexpat.a: $(EXPAT_SRC)/Makefile
	cd $(EXPAT_SRC); \
	$(EMMAKE) make install;

$(EXPAT_SRC)/Makefile: $(EXPAT_SRC)/configure
	cd $(EXPAT_SRC); \
	$(EMCONFIGURE) ./configure $(PREFIX) --enable-shared=no --without-getrandom --without-sys-getrandom;

$(EXPAT_SRC)/configure:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(EXPAT_URL); \
	tar -xf expat-$(EXPAT_VERSION).tar.gz;

########
# ZLIB #
########
ZLIB_SRC = $(SRC_DIR)/zlib-$(ZLIB_VERSION)

zlib: $(ROOT_DIR)/lib/libz.a

$(ROOT_DIR)/lib/libz.a: $(ZLIB_SRC)/Makefile
	export PATH=$(ROOT_DIR)/bin:$(PATH); \
	cd $(ZLIB_SRC); \
	$(EMMAKE) make install;

$(ZLIB_SRC)/Makefile: $(ZLIB_SRC)/configure
	export PATH=$(ROOT_DIR)/bin:$(PATH); \
	cd $(ZLIB_SRC); \
	$(EMCONFIGURE) ./configure $(PREFIX) --static;

$(ZLIB_SRC)/configure:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(ZLIB_URL); \
	tar -xf zlib-$(ZLIB_VERSION).tar.gz;

###########
# ICONV #
###########
ICONV_SRC = $(SRC_DIR)/libiconv-$(ICONV_VERSION)

iconv: $(ROOT_DIR)/lib/libiconv.a

$(ROOT_DIR)/lib/libiconv.a: $(ICONV_SRC)/Makefile
	cd $(ICONV_SRC); \
	$(EMMAKE) make lib/localcharset.h; \
    cd lib && $(EMMAKE) make install prefix='$(ROOT_DIR)' exec_prefix='$(ROOT_DIR)' libdir='$(ROOT_DIR)/lib';

$(ICONV_SRC)/Makefile: $(ICONV_SRC)/configure
	cd $(ICONV_SRC); \
	$(EMCONFIGURE) ./configure $(PREFIX) --enable-shared=no;

$(ICONV_SRC)/configure:
	mkdir -p $(SRC_DIR); \
	cd $(SRC_DIR); \
	wget -nc $(ICONV_URL); \
	tar -xf libiconv-$(ICONV_VERSION).tar.gz;
