"""Export schema images and PDF, and paginate the two Markdown reports locally."""
from pathlib import Path
import re,html,subprocess,sys,json
import pymupdf
ROOT=Path(__file__).resolve().parents[2]; PRE=ROOT/'tools/diagrams/preview'; EXE=r'D:\tools\drawio\draw.io.exe'

def markdown(text):
    out=[]; table=False; code=False
    for line in text.splitlines():
        if line.startswith('```'): code=not code; continue
        if line.startswith('|'):
            if re.match(r'^\|[\s:|\-]+$',line): continue
            if not table: out.append('<table>'); table=True
            out.append('<tr>'+''.join('<td>'+html.escape(c.strip())+'</td>' for c in line.strip('|').split('|'))+'</tr>'); continue
        if table: out.append('</table>'); table=False
        if not line.strip(): continue
        hit=re.match(r'^(#{1,3}) (.*)',line)
        if hit: out.append(f'<h{len(hit[1])}>'+html.escape(hit[2])+f'</h{len(hit[1])}>')
        else: out.append('<p>'+html.escape(line.removeprefix('- '))+'</p>')
    if table: out.append('</table>')
    return ''.join(out).replace('`','')

def reports():
    for source,target in [('02_Schema/Relational_Schema.md','02_Schema/Relational_Schema_Tables.pdf'),('03_Normalization/Normalization.md','03_Normalization/Normalization.pdf')]:
        if '--dictionary-only' in sys.argv and source.startswith('03_'): continue
        body=markdown((ROOT/source).read_text(encoding='utf-8-sig'))
        story=pymupdf.Story(html=body,user_css='body{font-family:Helvetica;font-size:10pt} h1{font-size:18pt} h2{font-size:14pt;page-break-before:always} h3{font-size:11pt} table{border-collapse:collapse;width:100%;font-size:8.5pt} td{border:0.5pt solid black;padding:4pt;vertical-align:top} p{margin:6pt 0} ',em=10)
        raw=PRE/(Path(target).stem+'_raw.pdf')
        writer=pymupdf.DocumentWriter(str(raw))
        def rectfn(rect_num,filled):
            media=pymupdf.Rect(0,0,842,595)
            return media,pymupdf.Rect(32,32,810,560),None
        story.write(writer,rectfn); writer.close(); del writer
        doc=pymupdf.open(raw)
        for i,p in enumerate(doc):
            p.insert_text((32,580),f'SCMS | Usman Ibrahim 24i-2038, Alishba Inam 24i-2036 | {i+1}',fontsize=8)
        doc.save(str(ROOT/target)); doc.close()
        print(target,flush=True)

def export():
    source=ROOT/'02_Schema/Relational_Schema.drawio'; base=[EXE,'--disable-gpu',r'--user-data-dir=D:\tools\drawio\scms-export-profile','--timeout','60','--export','--theme','light','--border','20']
    for i in range(1,6):
        target=PRE/f'schema_page_{i:02}.png'
        r=subprocess.run(base+['--format','png','--size','page','--page-index',str(i),'--output',str(target),str(source)],capture_output=True,text=True,timeout=100,creationflags=subprocess.CREATE_NO_WINDOW)
        assert r.returncode==0,(r.stdout,r.stderr); print('Exported schema page',i,flush=True)
    r=subprocess.run(base+['--format','pdf','--all-pages','--crop','--output',str(ROOT/'02_Schema/Relational_Schema.pdf'),str(source)],capture_output=True,text=True,timeout=100,creationflags=subprocess.CREATE_NO_WINDOW)
    assert r.returncode==0,(r.stdout,r.stderr)
if __name__=='__main__':
    if '--reports-only' not in sys.argv and '--dictionary-only' not in sys.argv: export()
    reports()
