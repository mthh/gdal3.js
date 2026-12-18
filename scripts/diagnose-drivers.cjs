#!/usr/bin/env node
/*
 * Diagnostic: lists GDAL drivers straight from the C API, the way
 * src/allJsFunctions/helper/drivers.js does, and reports any driver whose
 * metadata makes it fail. Also prints errors that gdal3.js would otherwise hide.
 *
 * Usage (from the repository root, after a build):
 *   node scripts/diagnose-drivers.cjs
 */
'use strict';

const path = require('path');

process.on('unhandledRejection', (e) => console.error('\n*** unhandledRejection:', e));
process.on('uncaughtException', (e) => console.error('\n*** uncaughtException:', e));

const root = path.resolve(__dirname, '..');
process.chdir(root);
const convert = require('xml-js');
const initGdalJs = require(path.join(root, 'dist/package/gdal3.node.js'));

const ITEMS = ['DMD_EXTENSIONS', 'DMD_EXTENSION', 'DMD_LONGNAME', 'DCAP_OPEN', 'DCAP_CREATE', 'DCAP_CREATECOPY', 'DCAP_RASTER', 'DCAP_VECTOR'];
const XML_ITEMS = ['DMD_OPENOPTIONLIST', 'DMD_CREATIONOPTIONLIST', 'DS_LAYER_CREATIONOPTIONLIST'];

// Same logic as xmlToJs() in src/allJsFunctions/helper/drivers.js
function xmlToJs(data) {
    if (!data) return null;
    const tempJs = convert.xml2js(data);
    if (tempJs.elements && tempJs.elements.length > 0 && tempJs.elements[0] && tempJs.elements[0].elements) {
        return tempJs.elements[0].elements.map((o) => {
            const temp = o.attributes;
            if (o.elements && o.elements.length > 0) {
                temp.options = o.elements.map((o2) => o2.elements[0].text);
            }
            return temp;
        });
    }
    return null;
}

(async () => {
    const Gdal = await initGdalJs({
        path: 'dist/package',
        logHandler: (t) => console.log(`[gdal stdout] ${t}`),
        errorHandler: (t) => console.error(`[gdal stderr] ${t}`),
    });
    const M = Gdal.Module;
    console.log(`gdal3.js lists: ${Object.keys(Gdal.drivers.raster).length} raster, ${Object.keys(Gdal.drivers.vector).length} vector`);

    const count = M.ccall('GDALGetDriverCount', 'number', [], []);
    console.log(`GDALGetDriverCount() = ${count}`);
    const getItem = (ptr, item) => M.ccall('GDALGetMetadataItem', 'string', ['number', 'string', 'string'], [ptr, item, null]);

    let failures = 0;
    for (let i = 0; i < count; i += 1) {
        const ptr = M.ccall('GDALGetDriver', 'number', ['number'], [i]);
        const name = M.ccall('GDALGetDescription', 'string', ['number'], [ptr]);
        const caps = ITEMS.map((it) => `${it}=${JSON.stringify(getItem(ptr, it))}`);
        if (i < 3 || name === 'Parquet') console.log(`#${i} ${name}: ${caps.join(' ')}`);
        for (const it of XML_ITEMS) {
            const xml = getItem(ptr, it);
            try {
                xmlToJs(xml);
            } catch (e) {
                failures += 1;
                console.log(`\n*** #${i} ${name} ${it}: ${e.message}`);
                console.log(xml);
            }
        }
    }
    console.log(`\n${count} drivers, ${failures} metadata parsing failure(s)`);
})().catch((e) => {
    console.error('\n*** init failed:', e);
    process.exit(1);
});
