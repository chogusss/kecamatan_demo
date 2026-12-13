export type ReportValue = string | number | null
export type ReportSection = { title: string; rows: { label: string; value: ReportValue }[] }
export type ReportInput = { territory: string; generatedAt: string; sections: ReportSection[]; monthly: { month: string; services: number | null; complaints: number | null }[] }

const disclaimer = 'Data demonstrasi. Bukan laporan resmi pemerintah.'
const formatValue = (value: ReportValue): string => value === null ? 'Tidak tersedia' : typeof value === 'number' ? value.toLocaleString('id-ID', { maximumFractionDigits: 2 }) : value
const formatDate = (value: string) => new Intl.DateTimeFormat('id-ID', { dateStyle: 'long', timeStyle: 'short', timeZone: 'Asia/Jakarta' }).format(new Date(value)) + ' WIB'
const fileName = (input: ReportInput, extension: string) => `pamulang-digital-laporan-${input.territory.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 80)}-${input.generatedAt.slice(0, 10)}.${extension}`

function download(data: Uint8Array, type: string, name: string) {
  const bytes = new Uint8Array(data.byteLength)
  bytes.set(data)
  const url = URL.createObjectURL(new Blob([bytes.buffer], { type }))
  const link = document.createElement('a')
  link.href = url
  link.download = name
  document.body.appendChild(link)
  link.click()
  link.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 10000)
}

function validate(input: ReportInput) {
  if (!input.territory.trim() || !Number.isFinite(Date.parse(input.generatedAt)) || !input.sections.length) throw new Error('Data laporan belum lengkap.')
  if (input.sections.some(section => section.rows.some(row => typeof row.value === 'number' && !Number.isFinite(row.value)))) throw new Error('Laporan memiliki nilai numerik yang tidak valid.')
}

export async function exportReportExcel(input: ReportInput) {
  validate(input)
  const { buildXlsx } = await import('./xlsxExport')
  type Cell = import('./xlsxExport').XlsxCell
  type Sheet = import('./xlsxExport').XlsxSheet
  const cell = (value: ReportValue, style = 0): Cell => ({ value: value ?? 'Tidak tersedia', style })
  const summary: Sheet = {
    name: 'Ringkasan', widths: [53, 35], frozenRows: 5,
    merges: ['A1:B1', 'A4:B4'], rowHeights: { 1: 34, 4: 25 },
    rows: [
      [cell('PAMULANG DIGITAL | LAPORAN WILAYAH', 1), {value:null,style:1}],
      [cell('Wilayah'), cell(input.territory)],
      [cell('Waktu pembaruan'), cell(formatDate(input.generatedAt))],
      [cell(disclaimer, 4)], []
    ]
  }
  for (const section of input.sections) {
    const heading = summary.rows.length + 1
    summary.rows.push([cell(section.title, 3), {value:null,style:3}])
    summary.merges!.push(`A${heading}:B${heading}`)
    summary.rowHeights![heading] = 25
    for (const item of section.rows) {
      summary.rows.push([cell(item.label), cell(item.value, typeof item.value === 'number' ? 5 : 0)])
      summary.rowHeights![summary.rows.length] = 23
    }
    summary.rows.push([])
  }
  const trend: Sheet = {
    name: 'Tren Bulanan', widths: [20, 24, 24], frozenRows: 1, rowHeights: {1:28},
    rows: [[cell('Bulan',2),cell('Pelayanan',2),cell('Pengaduan',2)]]
  }
  for (const item of input.monthly) trend.rows.push([cell(item.month),cell(item.services,typeof item.services==='number'?5:0),cell(item.complaints,typeof item.complaints==='number'?5:0)])
  trend.rows.push([], [cell('Bulan berjalan belum lengkap.')], [cell(disclaimer,4)])
  const buffer = buildXlsx([summary, trend], input.generatedAt)
  download(buffer, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', fileName(input, 'xlsx'))
}

export async function exportReportPdf(input: ReportInput) {
  validate(input)
  const { PDFDocument, StandardFonts, rgb } = await import('pdf-lib')
  const pdf = await PDFDocument.create()
  pdf.setTitle('Pamulang Digital - Laporan Wilayah')
  pdf.setAuthor('Pamulang Digital')
  pdf.setCreationDate(new Date(input.generatedAt))
  const regular = await pdf.embedFont(StandardFonts.Helvetica)
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold)
  const green = rgb(0.016, 0.471, 0.341)
  const dark = rgb(0.12, 0.15, 0.18)
  const muted = rgb(0.35, 0.38, 0.42)
  const margin = 42, width = 595.28, height = 841.89, bottom = 54
  const safe = (value: string) => value.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^\x20-\x7e]/g, '?')
  let page = pdf.addPage([width, height]), y = height - margin
  function text(value: string, x: number, top: number, size = 10, strong = false, color = dark) {
    page.drawText(safe(value), { x, y: top, size, font: strong ? bold : regular, color })
  }
  function header() {
    page.drawRectangle({ x: 0, y: height - 9, width, height: 9, color: green })
    text('PAMULANG DIGITAL', margin, height - 40, 10, true, green)
    text('Laporan statistik wilayah', margin, height - 67, 20, true)
    y = height - 93
  }
  function ensure(space: number) {
    if (y - space < bottom) { page = pdf.addPage([width, height]); header() }
  }
  function wrap(value: string, maxWidth: number, size = 10, strong = false) {
    const font = strong ? bold : regular
    const lines: string[] = []
    let line = ''
    for (const word of safe(value).split(/\s+/)) {
      const candidate = line ? `${line} ${word}` : word
      if (font.widthOfTextAtSize(candidate, size) <= maxWidth) { line = candidate; continue }
      if (line) lines.push(line)
      line = ''
      for (const char of word) {
        if (font.widthOfTextAtSize(line + char, size) > maxWidth && line) { lines.push(line); line = '' }
        line += char
      }
    }
    if (line || !lines.length) lines.push(line)
    return lines
  }
  function paragraph(value: string, size = 10, color = muted) {
    for (const line of wrap(value, width - 2 * margin, size)) { ensure(17); text(line, margin, y, size, false, color); y -= 15 }
    y -= 5
  }
  function section(title: string) {
    ensure(70)
    page.drawRectangle({ x: margin, y: y - 7, width: width - 2 * margin, height: 24, color: rgb(.925, .98, .95) })
    text(title, margin + 9, y + 1, 11, true, green)
    y -= 28
  }
  function row(label: string, value: string) {
    const left = wrap(label, 280), right = wrap(value, 205)
    const lineCount = Math.max(left.length, right.length)
    for (let i = 0; i < lineCount; i++) {
      ensure(20)
      if (left[i]) text(left[i], margin + 8, y)
      if (right[i]) text(right[i], margin + 303, y, 10, true)
      y -= 15
    }
    page.drawLine({ start: { x: margin, y: y + 4 }, end: { x: width - margin, y: y + 4 }, thickness: .4, color: rgb(.87, .89, .91) })
    y -= 8
  }
  header()
  paragraph('Wilayah: ' + input.territory, 11, dark)
  paragraph('Diperbarui: ' + formatDate(input.generatedAt))
  paragraph(disclaimer, 10, rgb(.57, .25, .05))
  for (const item of input.sections) { section(item.title); for (const metric of item.rows) row(metric.label, formatValue(metric.value)); y -= 13 }
  if (input.monthly.length) {
    section('Tren aktivitas enam bulan')
    for (const month of input.monthly) row(month.month, `Layanan: ${formatValue(month.services)} | Aduan: ${formatValue(month.complaints)}`)
    paragraph('Bulan berjalan belum lengkap.')
  }
  paragraph('Sumber: agregasi database demonstrasi Pamulang Digital sesuai cakupan akses akun. Nilai tanpa observasi ditampilkan sebagai Tidak tersedia.')
  const pages = pdf.getPages()
  pages.forEach((p, index) => {
    p.drawLine({ start: { x: margin, y: 40 }, end: { x: width - margin, y: 40 }, thickness: .5, color: muted })
    p.drawText('DOKUMEN DEMONSTRASI', { x: margin, y: 24, size: 8, font: regular, color: muted })
    p.drawText(`${index + 1} / ${pages.length}`, { x: width - margin - 30, y: 24, size: 8, font: regular, color: muted })
  })
  download(await pdf.save(), 'application/pdf', fileName(input, 'pdf'))
}
