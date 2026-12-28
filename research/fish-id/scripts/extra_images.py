"""Photos and illustrations that are not from iNaturalist -> out/images/*.jpg + cat/extra_images.json. Run from work/."""
import json,os
from PIL import Image
M='Resized and re-encoded; embedded metadata removed'; PD=('Public domain','https://creativecommons.org/publicdomain/mark/1.0/')
CSTP='https://www.fisheries.noaa.gov/new-england-mid-atlantic/atlantic-highly-migratory-species/shark-identification-cooperative-shark'
GR=('Mark Grace, NOAA Technical Report NMFS 153 (2001)','https://spo.nmfs.noaa.gov/sites/default/files/legacy-pdfs/tr153.pdf','noaa-grace')
L=[ # species, slug, source file, caption, creator, (licence, url), page, sourceID, note
('Moxostoma robustum','fws','extra/rr.jpg','Robust Redhorse','Brian Gratwicke',('CC-BY-2.0','https://creativecommons.org/licenses/by/2.0/'),'https://www.fws.gov/media/robust-redhorse-0','fws-robust',M),
('Kajikia albida','commons','extra/wm.jpg','White Marlin off North Carolina','Dominic Sherony',('CC-BY-SA-2.0','https://creativecommons.org/licenses/by-sa/2.0/'),'https://commons.wikimedia.org/wiki/File:White_Marlin_in_North_Carolina_1394318584.jpg','commons',M),
('Isurus paucus','noaa','cand/noaa/longfin_mako.jpg','Longfin Mako','NOAA Fisheries',PD,CSTP+'-2','noaa-cstp-cp',M),
('Carcharhinus altimus','noaa','cand/noaa/bignose_shark.jpg','Bignose Shark','NOAA Fisheries, Apex Predators Program',PD,CSTP,'noaa-cstp-ab',M),
('Carcharhinus signatus','noaa','cand/noaa/night_shark.jpg','Night Shark, head','NOAA Fisheries',PD,CSTP+'-2','noaa-cstp-cp',M),
('Alopias superciliosus','noaa','cand/noaa/bigeye_thresher_lateral_view.jpg','Bigeye Thresher, head','NOAA Fisheries',PD,CSTP,'noaa-cstp-ab',M),
('Alopias superciliosus','noaa-top','cand/noaa/bigeye_thresher_overhead_view.jpg','Bigeye Thresher, head from above','NOAA Fisheries',PD,CSTP,'noaa-cstp-ab',M),
('Odontaspis noronhai','noaa','extra/od1.jpg','Bigeye Sand Tiger caught off Hawaii','NOAA Pacific Islands Regional Office Observer Program',PD,'https://commons.wikimedia.org/wiki/File:Odontaspis_noronhai.jpg','commons',M),
('Cynoscion nothus','ku','cand/th/s5.png','Silver Seatrout, preserved museum specimen','University of Kansas Biodiversity Institute',('CC-BY-4.0','https://creativecommons.org/licenses/by/4.0/'),None,'ku-fish',M),
('Rhizoprionodon porosus','noaa-drawing','extra/porosusR-000.jpg','Caribbean Sharpnose Shark, drawing',GR[0],PD,GR[1],GR[2],'Extracted from the report and re-encoded'),
('Carcharhinus porosus','noaa-drawing','extra/porosusC-000.jpg','Smalltail Shark, drawing',GR[0],PD,GR[1],GR[2],'Extracted from the report and re-encoded'),
]
spec=json.load(open('cand/spec.json')) if os.path.exists('cand/spec.json') else []
os.makedirs('out/images',exist_ok=True); P={}
for sp,sl,src,cap,cr,(li,lu),pg,sid,md in L:
    try: im=Image.open(src).convert('RGB')
    except Exception as e: print('SKIPPED',src,e); continue
    if pg is None: pg=f"https://www.gbif.org/occurrence/{spec[5]['key']}"
    im.thumbnail((1000,1000),Image.LANCZOS); f=f"images/{sp.lower().replace(' ','-')}-{sl}.jpg"; im.save('out/'+f,quality=80,optimize=True,progressive=True)
    P.setdefault(sp,[]).append(dict(file=f,caption=cap,creator=cr,licence=li,licenceURL=lu,sourceURL=pg,modifications=md,isPrimary=sp not in P,_src=sid)); print(f,im.size)
json.dump(P,open('cat/extra_images.json','w'),indent=1)
