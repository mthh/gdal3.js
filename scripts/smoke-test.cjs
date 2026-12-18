#!/usr/bin/env node
/*
 * Smoke test of a packed gdal3.js (this fork):
 *   - the expected vector drivers are there (Parquet, Arrow, GeoJSON, GPKG...),
 *   - the raster drivers removed by this fork are absent,
 *   - GeoJSON -> GeoParquet -> GeoJSON round trips work with several codecs.
 *
 * Usage: node scripts/smoke-test.cjs <directory where gdal3.js is installed>
 * (the directory must contain node_modules/gdal3.js, see scripts/build-package.sh)
 */
'use strict';

const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { createRequire } = require('module');

const REQUIRED_VECTOR_DRIVERS = ['Parquet', 'Arrow', 'GeoJSON', 'GPKG', 'ESRI Shapefile', 'FlatGeobuf', 'CSV', 'SQLite'];
const REMOVED_RASTER_DRIVERS = ['GTiff', 'COG', 'PNG', 'JPEG', 'WEBP', 'GIF'];
const PARQUET_CODECS = ['SNAPPY', 'ZSTD', 'GZIP'];

// gdal3.js fills its driver list in Emscripten's onRuntimeInitialized, after the init
// promise is resolved: an error there becomes an unhandled rejection. Report it.
process.on('unhandledRejection', (e) => {
    console.error('Unhandled rejection (probably during gdal3.js initialisation):', e);
    process.exitCode = 1;
});

const INPUT = {
    type: 'FeatureCollection',
    features: [
        { type: 'Feature', properties: { name: 'Paris', pop: 2102650 }, geometry: { type: 'Point', coordinates: [2.3522, 48.8566] } },
        { type: 'Feature', properties: { name: 'Lyon', pop: 520774 }, geometry: { type: 'Point', coordinates: [4.8357, 45.764] } },
        { type: 'Feature', properties: { name: 'Marseille', pop: 873076 }, geometry: { type: 'Point', coordinates: [5.3698, 43.2965] } },
    ],
};

async function main() {
    const installDir = path.resolve(process.argv[2] || '.');
    const req = createRequire(path.join(installDir, 'package.json'));
    const pkgDir = path.dirname(req.resolve('gdal3.js/package.json'));
    const initGdalJs = req('gdal3.js/node');

    const work = fs.mkdtempSync(path.join(os.tmpdir(), 'gdal3js-smoke-'));
    const inputDir = path.join(work, 'input');
    const dest = path.join(work, 'output');
    fs.mkdirSync(inputDir);
    fs.mkdirSync(dest);
    const inputFile = path.join(inputDir, 'cities.geojson');
    fs.writeFileSync(inputFile, JSON.stringify(INPUT));

    // Like in a real project: run from the directory that holds node_modules,
    // gdal3.js then finds its .wasm/.data files in node_modules/gdal3.js/dist/package.
    process.chdir(installDir);
    assert(fs.existsSync(path.join(pkgDir, 'dist/package/gdal3WebAssembly.wasm')), 'no .wasm in the package');
    const Gdal = await initGdalJs({
        dest,
        logHandler: () => {},
    });
    // Let pending rejections from the initialisation be reported before going on.
    await new Promise((r) => { setImmediate(r); });
    if (process.exitCode) throw new Error('gdal3.js initialisation failed, see above');

    const raster = Object.keys(Gdal.drivers.raster).sort();
    const vector = Object.keys(Gdal.drivers.vector).sort();
    console.log(`Drivers: ${raster.length} raster, ${vector.length} vector`);
    console.log(`  raster: ${raster.join(', ')}`);
    console.log(`  vector: ${vector.join(', ')}`);

    REQUIRED_VECTOR_DRIVERS.forEach((d) => assert(vector.includes(d), `missing vector driver: ${d}`));
    REMOVED_RASTER_DRIVERS.forEach((d) => assert(!raster.includes(d), `raster driver should not be built: ${d}`));

    const source = (await Gdal.open(inputFile)).datasets[0];
    assert(source, 'cannot open the input GeoJSON');

    for (const codec of PARQUET_CODECS) {
        const name = `cities_${codec.toLowerCase()}`;
        const parquet = await Gdal.ogr2ogr(source, ['-f', 'Parquet', '-lco', `COMPRESSION=${codec}`], name);
        assert(fs.statSync(parquet.real).size > 0, `${codec}: empty Parquet file`);

        const reopened = (await Gdal.open(parquet.local)).datasets[0];
        assert(reopened, `${codec}: cannot reopen ${parquet.local}`);
        const back = await Gdal.ogr2ogr(reopened, ['-f', 'GeoJSON'], `${name}_back`);
        Gdal.close(reopened);

        const result = JSON.parse(fs.readFileSync(back.real, 'utf8'));
        assert.strictEqual(result.features.length, INPUT.features.length, `${codec}: feature count`);
        INPUT.features.forEach((f) => {
            const g = result.features.find((r) => r.properties.name === f.properties.name);
            assert(g, `${codec}: feature ${f.properties.name} lost`);
            assert.strictEqual(g.properties.pop, f.properties.pop, `${codec}: attribute`);
            assert.deepStrictEqual(g.geometry.coordinates, f.geometry.coordinates, `${codec}: geometry`);
        });

        // GeoParquet: GDAL writes the "geo" key in the Parquet file metadata.
        assert(fs.readFileSync(parquet.real).includes('"primary_column"'), `${codec}: no GeoParquet metadata`);
        console.log(`GeoJSON -> GeoParquet (${codec}) -> GeoJSON: OK`);
    }

    Gdal.close(source);
    fs.rmSync(work, { recursive: true, force: true });
    console.log('Smoke test passed.');
}

main().catch((err) => {
    console.error(err);
    process.exit(1);
});
