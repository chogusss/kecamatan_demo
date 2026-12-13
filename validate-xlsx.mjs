import assert from 'node:assert/strict';
import { buildXlsx } from './src/xlsxExport.ts';
import { unzipSync, strFromU8 } from 'fflate';
// Workbook compatibility was previously verified using ExcelJS.
// Keep regression tests independent of the removed dependency.

const bytes = buildXlsx([
  {name:'Ringkasan',widths:[53,35],frozenRows:2,merges:['A1:B1'],rowHeights:{1:34},rows:[[{value:'PAMULANG DIGITAL',style:1},{value:null,style:1}],[{value:'Jumlah penduduk'},{value:360,style:5}],[{value:'Data & informasi <simulasi>'},{value:'=1+1'}],[{value:'Rasio'},{value:87.25,style:5}]]},
  {name:'Tren Bulanan',widths:[20,24,24],frozenRows:1,rows:[[{value:'Bulan',style:2},{value:'Pelayanan',style:2},{value:'Pengaduan',style:2}],[{value:'Desember'},{value:0},{value:'Tidak tersedia'}]]}
], '2026-12-13T01:00:00Z');

const parts=unzipSync(bytes);
for(const name of ['[Content_Types].xml','_rels/.rels','xl/workbook.xml','xl/styles.xml','xl/worksheets/sheet1.xml','xl/worksheets/sheet2.xml']) assert.ok(parts[name],name);
console.log('PASS: required XLSX package parts');
const xml=strFromU8(parts['xl/worksheets/sheet1.xml']);
assert.ok(!xml.includes('<f>'));
assert.ok(xml.includes('&amp;')&&xml.includes('&lt;simulasi&gt;'));
console.log('PASS: XML escaping and literal formula-like text');
const workbookXml=strFromU8(parts['xl/workbook.xml']);
const trendXml=strFromU8(parts['xl/worksheets/sheet2.xml']);
const stylesXml=strFromU8(parts['xl/styles.xml']);
assert.equal((workbookXml.match(/<sheet /g)||[]).length,2);
assert.ok(workbookXml.includes('name="Ringkasan"'));
assert.ok(workbookXml.includes('name="Tren Bulanan"'));
assert.ok(xml.includes('<c r="B2" s="5"><v>360</v></c>'));
assert.ok(xml.includes('<c r="B4" s="5"><v>87.25</v></c>'));
assert.ok(xml.includes('t="inlineStr"><is><t xml:space="preserve">=1+1</t>'));
assert.ok(xml.includes('<mergeCell ref="A1:B1"/>'));
assert.ok(xml.includes('state="frozen"'));
assert.ok(stylesXml.includes('formatCode="#,##0.##"'));
assert.ok(trendXml.includes('<c r="B2"><v>0</v></c>'));
assert.ok(trendXml.includes('Tidak tersedia'));
console.log('PASS: workbook XML structure, numeric values, merged cells, formatting and frozen rows');
console.log('PASS: XLSX validation complete | '+bytes.length+' bytes');
