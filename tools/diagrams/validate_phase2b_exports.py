"""Check real schema exports and report PDF content, margins and page counts."""
from pathlib import Path
import unicodedata
import json,re,html,xml.etree.ElementTree as ET
from PIL import Image,ImageChops
import pymupdf
from relational_model import ROOT,load
PRE=ROOT/'tools/diagrams/preview'
def norm(s):return ''.join(unicodedata.normalize('NFKC',s).split())
def main():
    m,tables=load(); results=[]
    for name in ['02_Schema/Relational_Schema.pdf','02_Schema/Relational_Schema_Tables.pdf','03_Normalization/Normalization.pdf']:
        path=ROOT/name; doc=pymupdf.open(path); assert not doc.is_repaired and not doc.needs_pass
        text=unicodedata.normalize('NFKC',''.join(p.get_text() for p in doc))
        assert len(doc)>0
        for i,p in enumerate(doc):
            assert len(p.get_text().strip())>40,(name,i,'blank')
            for block in p.get_text('dict')['blocks']:
                for line in block.get('lines',[]):
                    for span in line['spans']:
                        assert p.rect.contains(pymupdf.Rect(span['bbox'])),(name,i,span)
        if name.endswith('Relational_Schema.pdf'):
            assert len(doc)==5
            dias=ET.parse(ROOT/'02_Schema/Relational_Schema.drawio').getroot().findall('diagram')
            for i,(dia,page) in enumerate(zip(dias,doc),1):
                assert norm(dia.get('name')) in norm(page.get_text())
                for c in dia.findall('mxGraphModel/root/mxCell'):
                    if c.get('vertex')=='1' and c.get('value'):
                        val=re.sub('<[^>]+>',' ',html.unescape(c.get('value')))
                        assert norm(val) in norm(page.get_text()),(i,val)
                image=Image.open(PRE/f'schema_page_{i:02}.png').convert('RGB'); assert min(image.size)>1000
                bounds=ImageChops.difference(image,Image.new('RGB',image.size,'white')).getbbox(); assert bounds and bounds[0]>3 and bounds[1]>3 and bounds[2]<image.width-3 and bounds[3]<image.height-3
                image.thumbnail((1800,1600)); image.save(PRE/f'schema_review_{i:02}.png')
                if i==4: page.get_pixmap(matrix=pymupdf.Matrix(.6,.6)).save(PRE/'schema_pdf_workshop.png')
        elif 'Tables' in name:
            for n,t in tables.items():
                assert n in text,n
                for col in t['columns']:
                    assert norm(col['name']) in norm(text),(n,col['name'])
                    assert norm(col['type']) in norm(text),(n,col['type'])
            for phrase in ['Atomic permissions and enforcement audit', '102-code', '234 role grants',
                           'CHECK rejects FALSE but accepts UNKNOWN', 'qty_consumed >= 0 AND qty_consumed + qty_returned <= qty_issued']:
                assert norm(phrase) in norm(text), (name, phrase)
            doc[1].get_pixmap().save(PRE/'dictionary_pdf_sample.png')
            doc[-1].get_pixmap(matrix=pymupdf.Matrix(1.5,1.5)).save(PRE/'dictionary_pdf_correction.png')
        else:
            for label in ['Customer Registration','Inquiry and consultant','Vehicle catalogue','Vehicle Booking','Workshop Job','Branch Stock','3NF but not BCNF','Historical facts']:
                assert norm(label) in norm(text),label
            doc[1].get_pixmap().save(PRE/'normalization_pdf_sample.png')
        results.append(dict(file=name,bytes=path.stat().st_size,pages=len(doc),result='PASS'))
    (ROOT/'tools/diagrams/phase2b_export_validation.json').write_text(json.dumps(results,indent=2),encoding='utf-8'); print(json.dumps(results,indent=2))
if __name__=='__main__':main()
