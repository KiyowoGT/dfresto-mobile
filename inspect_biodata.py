"""Detail inspection of biodata xlsx."""
import openpyxl

p = '/home/alstear/Projek/dfresto_mobile/docs/docs penerbitan/20260624_3._DOWNLOAD_FILE_TEMPLATE_BIODATA_PENCIPTA (1).xlsx'
wb = openpyxl.load_workbook(p)
ws = wb['Biodata']
print('merged:', sorted(str(r) for r in ws.merged_cells.ranges))
print('freeze:', ws.freeze_panes)
print('\nvalidations:')
for dv in ws.data_validations.dataValidation:
    print('  type=', dv.type, 'formula1=', dv.formula1, 'ranges=', dv.sqref)
print('\ncolumn widths:', {k: v.width for k, v in ws.column_dimensions.items()})
print('\nrow heights:', {k: v.height for k, v in ws.row_dimensions.items() if v.height})
print('\nall cells with style/border by row:')
for r in range(1, 12):
    cells = []
    for c in range(1, 22):
        cell = ws.cell(row=r, column=c)
        mark = '#' if cell.value is not None else '.'
        cells.append(mark)
    print(f'  r{r}: {"".join(cells)}  h={ws.row_dimensions[r].height}')

print('\n--- PRODI SHEET (full) ---')
ws2 = wb['Prodi']
for i in range(1, ws2.max_row + 1):
    v = ws2.cell(row=i, column=1).value
    if v:
        print(f'  {i}: {v}')
