import { zipSync, strToU8 } from 'fflate'

export type XlsxCell = { value: string | number | null; style?: number }
export type XlsxSheet = { name: string; widths: number[]; rows: XlsxCell[][]; merges?: string[]; frozenRows?: number; rowHeights?: Record<number, number> }

const declaration = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
const ns = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
const relNs = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
const packageNs = 'http://schemas.openxmlformats.org/package/2006/relationships'
const escapeXml = (value: string) => value.replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]/g, '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&apos;')

function columnName(index: number): string {
  let result = ''
  for (let n = index + 1; n > 0; n = Math.floor((n - 1) / 26)) result = String.fromCharCode(65 + (n - 1) % 26) + result
  return result
}

function cellXml(cell: XlsxCell, row: number, column: number) {
  const address = columnName(column) + row
  const style = Number.isInteger(cell.style) && cell.style! >= 0 && cell.style! <= 5 ? ` s="${cell.style}"` : ''
  if (cell.value === null) return `<c r="${address}"${style}/>`
  if (typeof cell.value === 'number') {
    if (!Number.isFinite(cell.value)) throw new Error('Nilai numerik spreadsheet tidak valid.')
    return `<c r="${address}"${style}><v>${cell.value}</v></c>`
  }
  return `<c r="${address}"${style} t="inlineStr"><is><t xml:space="preserve">${escapeXml(cell.value.slice(0,32767))}</t></is></c>`
}

function worksheetXml(sheet: XlsxSheet) {
  const frozen = Math.max(0, Math.min(sheet.rows.length, sheet.frozenRows || 0))
  const views = frozen ? `<sheetViews><sheetView workbookViewId="0"><pane ySplit="${frozen}" topLeftCell="A${frozen+1}" activePane="bottomLeft" state="frozen"/><selection pane="bottomLeft" activeCell="A${frozen+1}" sqref="A${frozen+1}"/></sheetView></sheetViews>` : '<sheetViews><sheetView workbookViewId="0"/></sheetViews>'
  const cols = sheet.widths.map((width,index)=>`<col min="${index+1}" max="${index+1}" width="${Math.max(1,Math.min(255,width))}" customWidth="1"/>`).join('')
  const rows = sheet.rows.map((cells,index)=>{
    const number=index+1, height=sheet.rowHeights?.[number]
    return `<row r="${number}"${height?` ht="${height}" customHeight="1"`:''}>${cells.map((cell,column)=>cellXml(cell,number,column)).join('')}</row>`
  }).join('')
  const merges=sheet.merges?.length?`<mergeCells count="${sheet.merges.length}">${sheet.merges.map(ref=>`<mergeCell ref="${escapeXml(ref)}"/>`).join('')}</mergeCells>`:''
  return `${declaration}<worksheet xmlns="${ns}"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>${views}<sheetFormatPr defaultRowHeight="15"/><cols>${cols}</cols><sheetData>${rows}</sheetData>${merges}<pageMargins left="0.5" right="0.5" top="0.6" bottom="0.6" header="0.3" footer="0.3"/><pageSetup paperSize="9" orientation="portrait" fitToWidth="1" fitToHeight="0"/></worksheet>`
}

const styles = `${declaration}<styleSheet xmlns="${ns}">
<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.##"/></numFmts>
<fonts count="5"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="17"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FF065F46"/><name val="Calibri"/></font><font><i/><sz val="11"/><color rgb="FF92400E"/><name val="Calibri"/></font></fonts>
<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF047857"/><bgColor indexed="64"/></patternFill></fill><fill><patternFill patternType="solid"><fgColor rgb="FFECFDF5"/><bgColor indexed="64"/></patternFill></fill></fills>
<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border><border><left/><right/><top/><bottom style="hair"><color rgb="FFE5E7EB"/></bottom><diagonal/></border></borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="6"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center"/></xf><xf numFmtId="0" fontId="2" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/><xf numFmtId="0" fontId="3" fillId="3" borderId="0" xfId="0" applyFont="1" applyFill="1"/><xf numFmtId="0" fontId="4" fillId="0" borderId="0" xfId="0" applyFont="1"/><xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>`

export function buildXlsx(sheets: XlsxSheet[], createdAt: string): Uint8Array {
  if (!sheets.length || sheets.length > 32) throw new Error('Jumlah worksheet tidak valid.')
  const names=new Set<string>()
  for(const sheet of sheets){
    if(!sheet.name.trim()||sheet.name.length>31||/[\\/:*?\[\]]/.test(sheet.name)||names.has(sheet.name.toLowerCase())) throw new Error('Nama worksheet tidak valid atau duplikat.')
    if(sheet.rows.length>1048576||sheet.rows.some(row=>row.length>16384))throw new Error('Ukuran worksheet melampaui batas Excel.')
    names.add(sheet.name.toLowerCase())
  }
  const parts: Record<string, Uint8Array> = {}
  const put=(path:string,xml:string)=>{parts[path]=strToU8(xml)}
  const sheetTypes=sheets.map((_,i)=>`<Override PartName="/xl/worksheets/sheet${i+1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')
  put('[Content_Types].xml',`${declaration}<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/><Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>${sheetTypes}</Types>`)
  put('_rels/.rels',`${declaration}<Relationships xmlns="${packageNs}"><Relationship Id="rId1" Type="${relNs}/officeDocument" Target="xl/workbook.xml"/><Relationship Id="rId2" Type="${packageNs}/metadata/core-properties" Target="docProps/core.xml"/></Relationships>`)
  put('docProps/core.xml',`${declaration}<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"><dc:creator>Pamulang Digital</dc:creator><dc:title>Laporan Wilayah Demonstrasi</dc:title><dcterms:created xsi:type="dcterms:W3CDTF">${escapeXml(new Date(createdAt).toISOString())}</dcterms:created></cp:coreProperties>`)
  put('xl/workbook.xml',`${declaration}<workbook xmlns="${ns}" xmlns:r="${relNs}"><bookViews><workbookView/></bookViews><sheets>${sheets.map((sheet,i)=>`<sheet name="${escapeXml(sheet.name)}" sheetId="${i+1}" r:id="rId${i+1}"/>`).join('')}</sheets></workbook>`)
  put('xl/_rels/workbook.xml.rels',`${declaration}<Relationships xmlns="${packageNs}">${sheets.map((_,i)=>`<Relationship Id="rId${i+1}" Type="${relNs}/worksheet" Target="worksheets/sheet${i+1}.xml"/>`).join('')}<Relationship Id="rId${sheets.length+1}" Type="${relNs}/styles" Target="styles.xml"/></Relationships>`)
  put('xl/styles.xml',styles)
  sheets.forEach((sheet,i)=>put(`xl/worksheets/sheet${i+1}.xml`,worksheetXml(sheet)))
  return zipSync(parts,{level:6})
}
