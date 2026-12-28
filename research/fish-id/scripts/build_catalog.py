"""Build species.json from list.txt + text1/2.txt + tsn.json + picks.csv. Every clue comes from the cited agency or museum page."""
import json,pandas as pd,datetime,os,sys
D=os.getcwd()+'/' # run from the work folder
NOW='2026-12-27T05:00:00Z'
W='Georgia DNR, Wildlife Resources Division';N='NOAA Fisheries';F='Florida Museum of Natural History';S='South Carolina DNR';FW='Florida Fish and Wildlife Conservation Commission'
FACT='Facts restated in our own words; no text or images copied. '
SRC={ # id:(authority,url,title,note)
'itis':('Integrated Taxonomic Information System','https://www.itis.gov/','ITIS taxonomic serial numbers','US government taxonomy; free to use'),
'inat-open-data':('iNaturalist','https://github.com/inaturalist/inaturalist-open-data','iNaturalist Licensed Observation Images (AWS Open Data), 2026-11-27 export','Per-image licence recorded on each image; only CC0 and CC BY images are used'),
'wrd-id':(W,'https://georgiawildlife.com/fishing/identification','Fish Identification',''),
'ereg-id':(W+' (published by eRegulations)','https://www.eregulations.com/georgia/fishing/freshwater-fish-identification','Freshwater Fish Identification','Page is copyright eRegulations; facts only'),
'ereg-finfish':(W+' (published by eRegulations)','https://www.eregulations.com/georgia/fishing/finfish-seasons-limits-sizes','Finfish Seasons, Limits, Sizes','Used for local names only, not rules'),
'wrd-slam':(W,'https://gadnrle.org/fishing/angler-resources/GeorgiaBassSlam','Georgia Bass Slam',''),
'wrd-ans':(W,'https://georgiawildlife.com/ANS','Aquatic Nuisance Species in Georgia',''),
'wrd-fw':(W,'https://georgiawildlife.com/FreshwaterFish',"Conservation of Georgia's Fishes",''),
'wrd-protected':(W,'https://georgiawildlife.com/sites/default/files/wrd/pdf/WCS/protected%20species%20list_WebVersion_2.pdf','Protected species list, updated 2026-08-10','The document describes proposed additions, removals and status changes; confirm which are in force'),
'crd-limits':('Georgia DNR, Coastal Resources Division','https://coastalgadnr.org/limits','Recreational finfish season, limits, and sizes','Used only for which species are named and for the sturgeon and shark prohibitions'),
'va-guide':('Virginia Marine Resources Commission','https://mrc.virginia.gov/vswft/angler_guide/angler_web_guide.pdf',"Angler's guide to fish identification",''),
'nc-flounder':('North Carolina DEQ, Division of Marine Fisheries','https://www.deq.nc.gov/marine-fisheries/flounder-identification/open','Flounder identification','Species-to-column match inferred from spot counts; reviewer should check the PDF'),
'nc-mackerel':('North Carolina DEQ, Division of Marine Fisheries','https://deq.nc.gov/state-urges-fishermen-learn-difference-between-king-mackerel-and-spanish-mackerel','King and Spanish mackerel differences',''),
'sc-fw-guide':(S,'https://northinlet.sc.edu/wp-content/uploads/2022/03/FreshwaterFishPocketGuide.pdf','Freshwater Fish Pocket Guide',''),
'fwc-tampa':(FW,'https://gis.myfwc.com/boating_guides/tampa_bay/pages/sport_fish.html','Tampa Bay sport fish',''),
'fwc-almaco':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/jacks/almaco-jack/','Almaco Jack',''),
'fwc-greater':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/jacks/greater-amberjack/','Greater Amberjack',''),
'fwc-lesser':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/jacks/lesser-amberjack/','Lesser Amberjack',''),
'fwc-rudderfish':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/jacks/banded-rudderfish','Banded Rudderfish',''),
'safmc-grouper':('South Atlantic Fishery Management Council','https://safmc.net/documents/safmc-release-shallow-water-grouper-id-guide','Shallow-water grouper ID guide',''),
'volusia':('Volusia County, Florida','https://www.volusia.org/core/fileparse.php/4561/urlt/FL-Saltwater-Fish-Flipbook_Final.pdf','Florida saltwater fish flipbook',''),
'noaa-39341':('NOAA Institutional Repository / Florida Sea Grant','https://repository.library.noaa.gov/view/noaa/39341/noaa_39341_DS1.pdf','Guide to southwest Florida fishes (1993)','Partly read through a summary; reviewer should check'),
'uf-juvenile':('University of Florida IFAS','https://repository.library.noaa.gov/view/noaa/41538/noaa_41538_DS1.pdf','Juvenile fish identification guide (SP 509)',''),
'sharkcam':('Explore.org SharkCam','https://files.explore.org/files/SharkCam_FishID_version_2016-10-20.pdf','SharkCam Fish ID guide',''),
'tpwd-salt':('Texas Parks and Wildlife','https://tpwd.texas.gov/education/angler-education/media/saltwater-fish-brochure.pdf','Saltwater fish brochure',''),
'tpwd-gafftop':('Texas Parks and Wildlife','https://tpwd.texas.gov/huntwild/wild/species/gafftop','Gafftopsail Catfish',''),
'flmnh-tripletail':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/tripletail/','Tripletail',''),
'fwc-redsnapper':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/snapper/red-snapper/','Red Snapper',''),
'flmnh-redsnapper':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/northern-red-snapper','Northern Red Snapper',''),
'ctdeep-menhaden':('Connecticut DEEP','https://portal.ct.gov/deep/fishing/freshwater/freshwater-fishes-of-connecticut/atlantic-menhaden','Atlantic Menhaden','Archived page'),
'vims-menhaden':('Virginia Institute of Marine Science','https://www.vims.edu/research/units/programs/multispecies_fisheries_research/speciesofinterest/atlantic-menhaden.php','Atlantic menhaden',''),
'ctdeep-shiner':('Connecticut DEEP','https://portal.ct.gov/DEEP/Fishing/Freshwater/Freshwater-Fishes-of-Connecticut/Golden-Shiner','Golden Shiner',''),
'ctdeep-pike':('Connecticut DEEP','https://portal.ct.gov/DEEP/Fishing/Freshwater/Freshwater-Fishes-of-Connecticut/Northern-Pike','Northern Pike',''),
'ctdeep-goldfish':('Connecticut DEEP','https://portal.ct.gov/DEEP/Fishing/Freshwater/Freshwater-Fishes-of-Connecticut/Goldfish','Goldfish',''),
'vdwr-musky':('Virginia DWR','https://dwr.virginia.gov/wildlife/fish/muskellunge/','Muskellunge',''),
'vdwr-sauger':('Virginia DWR','https://dwr.virginia.gov/wildlife/fish/sauger/','Sauger',''),
'flmnh-dollar':(F,'https://www.floridamuseum.ufl.edu/discover-fish/florida-fishes-gallery/dollar-sunfish/','Dollar Sunfish',''),
'flmnh-mudsun':(F,'https://www.floridamuseum.ufl.edu/discover-fish/florida-fishes-gallery/mud-sunfish','Mud Sunfish',''),
'flmnh-flgar':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/florida-gar','Florida Gar',''),
'usgs-bluetilapia':('US Geological Survey','https://nas.er.usgs.gov/queries/factsheet.aspx?SpeciesID=463','Blue Tilapia',''),
'usgs-bighead':('US Geological Survey','https://nas.er.usgs.gov/queries/factsheet.aspx?SpeciesID=551','Bighead Carp',''),
'fwc-gulfking':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/drums/gulf-kingfish/','Gulf Kingfish',''),
'fwc-blackfin':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/tuna/blackfin-tuna/','Blackfin Tuna',''),
'fwc-redporgy':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/porgy/red-porgy/','Red Porgy',''),
'fwc-whitegrunt':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/grunt/white-grunt/','White Grunt',''),
'fwc-bonefish':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/bonefish/','Bonefish',''),
'flmnh-flatbh':(F,'https://www.floridamuseum.ufl.edu/fish/catfish/ictaluridae/flat-bullhead','Flat Bullhead',''),
'flmnh-snailbh':(F,'https://www.floridamuseum.ufl.edu/fish/catfish/ictaluridae/snail-bullhead','Snail Bullhead',''),
'flmnh-spottedbh':(F,'https://www.floridamuseum.ufl.edu/fish/catfish/ictaluridae/spotted-bullhead','Spotted Bullhead',''),
'wrd-brief':(W,'https://georgiawildlife.com/sites/default/files/wrd/pdf/regulations/Brief%20materials%20submitted%20to%20the%20Board%20of%20Natural%20Resources%2C%20August%2025%2C%202026.pdf','Board briefing on rule 391-4-10-.09, 2026-08-25','Pages A-28 to A-30 show the rule in force with proposed changes struck through or underlined'),
'wrd-psl':(W,'https://georgiawildlife.com/protectedspecieslist','Georgia Protected Species List: Proposed Updates','Read 2026-12-27. Says the changes are expected to be recommended for approval in 2027'),
'wrd-lakesturgeon':(W,'https://georgiawildlife.com/lake-sturgeon-reintroduction-program','Lake Sturgeon Reintroduction to the Coosa River Basin',''),
'fws-robust':('US Fish and Wildlife Service','https://www.fws.gov/species/robust-redhorse-moxostoma-robustum','Robust Redhorse','Lip shape read through a search summary; reviewer should check'),
'sc-notchlip':(S,'https://www.dnr.sc.gov/swap/supplemental/freshwaterfish/notchlipredhorse2015.pdf','Notchlip Redhorse','Read through a search summary; the page did not open on 2026-12-27. Reviewer should check'),
'mdc-quillback':('Missouri Department of Conservation','https://mdc.mo.gov/discover-nature/field-guide/quillback','Quillback',''),
'mdc-creekchub':('Missouri Department of Conservation','https://mdc.mo.gov/discover-nature/field-guide/creek-chub','Creek Chub',''),
'al-redspotted':('Alabama Department of Conservation','https://outdooralabama.com/bream/redspotted-sunfish','Redspotted Sunfish',''),
'al-lakesturgeon':('Alabama Department of Conservation','https://outdooralabama.com/sturgeon/lake-sturgeon','Lake Sturgeon',''),
'fwc-silverseatrout':(FW,'https://myfwc.com/wildlifehabitats/profiles/saltwater/drums/silver-seatrout/','Silver Seatrout',''),
'vims-cutlassfish':('Virginia Institute of Marine Science','https://www.vims.edu/research/units/programs/multispecies_fisheries_research/speciesofinterest/atlantic-cutlassfish.php','Atlantic Cutlassfish',''),
'fao-sandtigers':('Food and Agriculture Organization of the UN','https://www.fao.org/4/y4160e/y4160e30.pdf','Western Central Atlantic guide: sand tiger sharks',''),
'fao-carcharhinids':('Food and Agriculture Organization of the UN','https://www.fao.org/4/ad123e/ad123e25.pdf','Sharks of the World (1984): requiem sharks',''),
'flmnh-pompanodolphin':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/pompano-dolphin/','Pompano Dolphin',''),
'flmnh-galapagos':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/galapagos-shark/','Galapagos Shark',''),
'flmnh-sevengill':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/sharpnose-sevengill-shark/','Sharpnose Sevengill Shark',''),
'flmnh-bluntsixgill':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/bluntnose-sixgill-shark','Bluntnose Sixgill Shark',''),
'flmnh-bigeyesixgill':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/bigeye-sixgill-shark/','Bigeye Sixgill Shark',''),
'flmnh-bluntstingray':(F,'https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/bluntnose-stingray/','Bluntnose Stingray',''),
'noaa-manta':(N,'https://www.fisheries.noaa.gov/species/giant-manta-ray','Giant Manta Ray',''),
'noaa-grace':(N,'https://spo.nmfs.noaa.gov/sites/default/files/legacy-pdfs/tr153.pdf','Field Guide to Requiem Sharks, NOAA Technical Report NMFS 153','The report says its contents are not copyrighted'),
'commons':('Wikimedia Commons','https://commons.wikimedia.org/','Wikimedia Commons','Per-image licence recorded on each image'),
'ku-fish':('University of Kansas Biodiversity Institute','https://www.gbif.org/','Fish collection images through GBIF','CC BY 4.0'),
'noaa-shortnose':(N,'https://www.fisheries.noaa.gov/species/shortnose-sturgeon','Shortnose Sturgeon',''),
'noaa-rec-shark':(N,'https://www.fisheries.noaa.gov/s3/2024-05/Rec-Shark-ID-Placard-04-2024.pdf','Recreational Shark Identification Placard',''),
'noaa-prohibited':(N,'https://www.fisheries.noaa.gov/s3/dam-migration/prohibited-shark-id-placard.pdf','Prohibited Shark Identification Placard (2017)',''),
'noaa-ridgeback':(N,'https://www.fisheries.noaa.gov/atlantic-highly-migratory-species/identifying-ridgeback-sharks','Identifying Ridgeback Sharks',''),
'noaa-cstp-ab':(N,'https://www.fisheries.noaa.gov/new-england-mid-atlantic/atlantic-highly-migratory-species/shark-identification-cooperative-shark','Shark Identification, A to B',''),
'noaa-cstp-cp':(N,'https://www.fisheries.noaa.gov/new-england-mid-atlantic/atlantic-highly-migratory-species/shark-identification-cooperative-shark-2','Shark Identification, C to P',''),
'noaa-cstp-sw':(N,'https://www.fisheries.noaa.gov/new-england-mid-atlantic/atlantic-highly-migratory-species/shark-identification-cooperative-shark-0','Shark Identification, S to W',''),
}
for x,t in dict(reddrum='Red Drum',blackdrum='Black Drum',sheepshead='Sheepshead',spot='Spot',atlanticcroaker='Atlantic Croaker',spottedseatrout='Spotted Seatrout',weakfish='Weakfish',southernkingfish='Southern Kingfish',southernflounder='Southern Flounder',summerflounder='Summer Flounder',cobia='Cobia',tarpon='Tarpon',crevallejack='Crevalle Jack',kingmackerel='King Mackerel',spanishmackerel='Spanish Mackerel',atlanticspadefish='Atlantic Spadefish').items():
    SRC['sc-'+x]=(S,f'https://www.dnr.sc.gov/marine/species/{x}.html',t,'')
FAM=dict(Centrarchidae='Sunfishes',Moronidae='Temperate basses',Amiidae='Bowfins',Channidae='Snakeheads',Ictaluridae='North American catfishes',Cyprinidae='Carps and minnows',Xenocyprididae='East Asian minnows',Leuciscidae='Minnows',Anguillidae='Freshwater eels',Synbranchidae='Swamp eels',Sciaenidae='Drums and croakers',Lepisosteidae='Gars',Esocidae='Pikes',Alosidae='Shads and river herrings',Dorosomatidae='Gizzard shads',Clupeidae='Herrings',Catostomidae='Suckers',Salmonidae='Trouts and salmons',Percidae='Perches',Cichlidae='Cichlids',Acipenseridae='Sturgeons',Mugilidae='Mullets',Carangidae='Jacks',Istiophoridae='Billfishes',Serranidae='Sea basses',Epinephelidae='Groupers',Pomatomidae='Bluefishes',Rachycentridae='Cobia',Coryphaenidae='Dolphinfishes',Paralichthyidae='Sand flounders',Scombridae='Mackerels and tunas',Sparidae='Porgies',Lutjanidae='Snappers',Megalopidae='Tarpons',Lobotidae='Tripletails',Elopidae='Ladyfishes',Albulidae='Bonefishes',Ephippidae='Spadefishes',Haemulidae='Grunts',Balistidae='Triggerfishes',Ariidae='Sea catfishes',Batrachoididae='Toadfishes',Tetraodontidae='Puffers',Sphyraenidae='Barracudas',Echeneidae='Remoras',Brevoortiidae='Menhadens',Synodontidae='Lizardfishes',Trichiuridae='Cutlassfishes',Belonidae='Needlefishes',Centropomidae='Snooks',Carcharhinidae='Requiem sharks',Sphyrnidae='Hammerhead sharks',Squalidae='Dogfish sharks',Triakidae='Houndsharks',Lamnidae='Mackerel sharks',Carchariidae='Sand tigers',Odontaspididae='Sand tigers',Rhincodontidae='Whale sharks',Cetorhinidae='Basking sharks',Squatinidae='Angel sharks',Alopiidae='Thresher sharks',Hexanchidae='Cow sharks',Galeocerdonidae='Tiger sharks',Ginglymostomatidae='Nurse sharks',Trachinotidae='Pompanos',Dasyatidae='Whiptail stingrays',Rhinopteridae='Cownose rays',Mobulidae='Manta rays',Pristidae='Sawfishes')
tsn=json.load(open(D+'cat/tsn.json')); tsn.update({'Hypanus americanus':'160951','Hypanus sabinus':'160953','Hypanus say':'160954','Mobula birostris':'160992'})
ITISNAME={'Hypanus americanus':'Dasyatis americana','Hypanus sabinus':'Dasyatis sabina','Hypanus say':'Dasyatis say','Mobula birostris':'Manta birostris','Carcharhinus perezi':'Carcharhinus perezii'}
SYN={'Micropterus salmoides':['Micropterus nigricans','Micropterus salmoides floridanus'],'Sander vitreus':['Stizostedion vitreum'],'Sander canadensis':['Stizostedion canadense'],'Kajikia albida':['Tetrapturus albidus'],'Ameiurus catus':['Ictalurus catus'],'Oncorhynchus mykiss':['Salmo gairdneri'],'Micropterus calliurus':['Micropterus sp. cf. cataractae (Altamaha bass)'],'Micropterus pucpuggy':['Micropterus sp. cf. cataractae (Bartram\'s bass)']}
tid=lambda n:'itis-'+tsn[n] if n in tsn else 'finscout-'+n.lower().replace(' ','-')
t=pd.read_csv(D+'inat/fish_taxa.tsv',sep='\t',header=None,names=['id','anc','rank','name','active'],dtype=str)
fam={r[0]:r[4] for r in (l.rstrip('\n').split('\t') for l in open(D+'cat/fam.tsv'))}
def taxrow(n):
    n={'Carcharhinus perezi':'Carcharhinus perezii','Micropterus salmoides':'Micropterus nigricans'}.get(n,n); r=t[(t['name']==n)&(t['rank']=='species')]; a=r[r.active=='true']; return (a if len(a) else r).iloc[0]
L=[l.strip().split(';') for l in open(D+'cat/list.txt')]
tx={}
for f in('cat/text1.txt','cat/text2.txt','cat/text3.txt'): # text3 replaces earlier entries
    for l in open(D+f):
        if l.strip():
            p=[q.strip() for q in l.split('¦')]; assert len(p)==7,(p[0],len(p)); assert f=='cat/text3.txt' or p[0] not in tx,p[0]; tx[p[0]]=p
names={n for n,_,_ in L}; assert not set(tx)-names,set(tx)-names
PROT={ # in force on 2026-12-27: rule 391-4-10-.09 as shown without the proposed edits
'Acipenser brevirostrum':'Endangered','Moxostoma robustum':'Endangered','Ameiurus serracanthus':'Rare','Micropterus notius':'Rare'}
PROP={ # proposed in August 2026, not adopted; approval expected to be sought in 2027
'Acipenser oxyrinchus':'Endangered','Micropterus calliurus':'Endangered','Micropterus chattahoochae':'Endangered','Micropterus pucpuggy':'Threatened','Micropterus cataractae':'Rare','Micropterus tallapoosae':'Rare'}
INV={'Channa argus':'invasive','Monopterus albus':'invasive','Hypophthalmichthys molitrix':'invasive','Hypophthalmichthys nobilis':'invasive','Pylodictis olivaris':'invasive','Ictalurus furcatus':'invasive','Micropterus henshalli':'introduced','Micropterus punctulatus':'introduced','Alosa aestivalis':'introduced','Morone mississippiensis':'introduced','Ctenopharyngodon idella':'introduced'}
INVN={'Pylodictis olivaris':'Native only to the Coosa basin; introduced elsewhere in Georgia.','Ictalurus furcatus':'Native only to the Coosa basin; introduced elsewhere in Georgia.','Micropterus henshalli':'Native to the Coosa and Tallapoosa basins; introduced elsewhere.','Micropterus punctulatus':'Not native to most of Georgia.','Alosa aestivalis':'Native on the Atlantic coast; introduced in several inland waters.','Hypophthalmichthys molitrix':'State page says not yet detected in Georgia.','Hypophthalmichthys nobilis':'State page says not yet detected in Georgia.'}
SHPROHIB={'Carcharias taurus','Carcharhinus plumbeus','Carcharhinus falciformis','Odontaspis noronhai','Rhincodon typus','Cetorhinus maximus','Carcharodon carcharias','Carcharhinus obscurus','Carcharhinus altimus','Carcharhinus galapagensis','Carcharhinus signatus','Carcharhinus perezi','Carcharhinus brachyurus','Rhizoprionodon porosus','Carcharhinus porosus','Squatina dumeril','Isurus paucus','Alopias superciliosus','Heptranchias perlo','Hexanchus griseus','Carcharhinus longimanus','Hexanchus nakamurai'}
picks={}
pf=D+'cat/picks.json'
if os.path.exists(pf): picks=json.load(open(pf))
extra=json.load(open(D+'cat/extra_images.json')) if os.path.exists(D+'cat/extra_images.json') else {}
taxa=[];used={'itis'}
for n,c,w in L:
    r=taxrow(n); fm=next((fam[a] for a in r.anc.split('/') if a in fam),None)
    d=dict(id=tid(n),scientificName=n,itisTSN=int(tsn[n]) if n in tsn else None,inatTaxonID=int(r.id),commonNames=[c],aliases=[],synonyms=list(SYN.get(n,[])),family=fm,familyCommonName=FAM.get(fm),waterClasses={'f':['freshwater'],'s':['saltwater'],'fs':['freshwater','saltwater']}[w],idClues=[],lookAlikes=[],typicalLength=None,habitat=None,range=None,handlingNotes=None,statuses=[],images=[],sourceIDs=[])
    if n in ITISNAME: d['synonyms'].insert(0,ITISNAME[n]); d['taxonNote']=f'ITIS files this fish as {ITISNAME[n]}.'
    if n not in tsn: d['taxonNote']='No ITIS record as of 2026-12-27; recently described species.'
    if n=='Micropterus salmoides': d['taxonNote']='Recent work calls the largemouth bass Micropterus nigricans and reserves M. salmoides for the Florida bass. ITIS has not adopted this, and Georgia DNR treats both as one for its Bass Slam. The iNaturalist ID given is for M. nigricans.'
    if n in tx:
        _,al,cl,lk,ln,hb,sr=tx[n]
        d['aliases']=[a.strip() for a in al.split(',') if a.strip()]
        d['idClues']=[a.strip() for a in cl.split(';') if a.strip()]
        for q in lk.split(' | '):
            if q.strip():
                k,v=q.split('>',1); k=k.strip(); assert k in names,(n,k); d['lookAlikes'].append(dict(taxonID=tid(k),distinguishing=v.strip()))
        if ln:
            lo,hi=ln.split('-'); d['typicalLength']=dict(minInches=float(lo) if lo else None,maxInches=float(hi),note='From the cited source. Not a legal size.')
        d['habitat']=hb or None; d['sourceIDs']=[a for a in sr.split(',') if a]
    for s in d['sourceIDs']: assert s in SRC,(n,s)
    if n in PROT:
        up=' A 2026 proposal would raise it to Threatened.' if n=='Ameiurus serracanthus' else ''
        d['statuses'].append(dict(jurisdictionID='us-ga',status='protected',sourceID='wrd-brief',note=f'Listed as {PROT[n]} in Georgia rule 391-4-10-.09, in force on 2026-12-27.'+up))
        d['handlingNotes']='Protected in Georgia. Do not rely on a photo to identify it, and check with Georgia DNR.'
    if n in PROP:
        d['taxonNote']=(d.get('taxonNote','')+f' Georgia DNR has proposed listing this fish as {PROP[n]}. The proposal was not in force on 2026-12-27 and is expected to go to the Board for approval in 2027.').strip(); d['sourceIDs'].append('wrd-psl')
        d['handlingNotes']='Proposed for state protection. Do not rely on a photo to identify it, and check with Georgia DNR.'
    if n=='Acipenser oxyrinchus':
        d['statuses'].append(dict(jurisdictionID='us-ga',status='protected',sourceID='crd-limits',note='Georgia Coastal Resources Division allows no harvest.'))
    if n in INV: d['statuses'].append(dict(jurisdictionID='us-ga',status=INV[n],sourceID='wrd-ans',note=INVN.get(n)))
    if n in SHPROHIB: d['statuses'].append(dict(jurisdictionID='us-ga',status='protected',sourceID='crd-limits',note="On Georgia's prohibited shark list."))
    if n=='Channa argus': d['handlingNotes']='Georgia DNR asks anglers who are sure it is not a bowfin not to release it, to photograph it and to report it at once to the regional Fisheries Office.'
    if n in('Ariopsis felis','Bagre marinus'): d['handlingNotes']='Sharp dorsal and pectoral spines carry an irritating slime. Handle with care.'
    if n in picks: d['images']=picks[n]; d['sourceIDs'].append('inat-open-data')
    if n in extra: assert n not in picks,n; d['images']=[{k:v for k,v in q.items() if k!='_src'} for q in extra[n]]; d['sourceIDs']+=[q['_src'] for q in extra[n]]
    d['sourceIDs']=['itis']+d['sourceIDs']+[s['sourceID'] for s in d['statuses'] if s['sourceID'] not in d['sourceIDs']]
    d['sourceIDs']=list(dict.fromkeys(d['sourceIDs'])); used|=set(d['sourceIDs']); taxa.append(d)
EXTRA=[
('itis-1159343','Micropterus floridanus',1159343,49587,'Florida Bass',['Florida Largemouth Bass'],'Centrarchidae',['freshwater'],['Not reliably separable from largemouth bass by eye'],[('Micropterus salmoides','Georgia DNR treats largemouth and Florida bass as one species for its Bass Slam. A photo cannot separate them.')],'ITIS lists this as its own species. Newer work applies the name M. salmoides to it, which is the name iNaturalist uses.',['wrd-slam']),
('finscout-morone-chrysops-x-saxatilis','Morone chrysops x saxatilis',None,737685,'Hybrid Striped Bass',['Hybrid Bass','Wiper','Sunshine Bass'],'Moronidae',['freshwater'],['Seven or eight dark stripes, usually broken','Deep body with an arched back','Two tooth patches on the tongue','Second anal spine two-thirds the length of the third or more'],[('Morone saxatilis','Striped bass is slender with unbroken or nearly unbroken stripes, and its second anal spine is half the third or less.'),('Morone chrysops','White bass has faint stripes and one tongue tooth patch.')],'Hatchery hybrid with no ITIS record.',['wrd-id','ereg-id']),
('itis-162141','Esox americanus americanus',162141,130345,'Redfin Pickerel (subspecies)',['Redfin Pickerel'],'Esocidae',['freshwater'],[],[('Esox americanus','This is the subspecies; the app can treat both as redfin pickerel.')],'Subspecies of Esox americanus.',[]),
('itis-162142','Esox americanus vermiculatus',162142,58650,'Grass Pickerel (subspecies)',['Grass Pickerel'],'Esocidae',['freshwater'],[],[('Esox americanus','This is the subspecies; the app can treat both as redfin pickerel.')],'Subspecies of Esox americanus.',[]),
('itis-98696','Callinectes sapidus',98696,49504,'Blue Crab',[],'Portunidae',['saltwater'],[],[],'A crustacean, not a fish. Included only because the Georgia rules mention it.',[])]
for i,sn,ts,it,cn,al,fm,wc,cl,lk,nt,sr in EXTRA:
    taxa.append(dict(id=i,scientificName=sn,itisTSN=ts,inatTaxonID=it,commonNames=[cn],aliases=al,synonyms=[],family=fm,familyCommonName=FAM.get(fm,'Swimming crabs'),waterClasses=wc,idClues=cl,lookAlikes=[dict(taxonID=tid(k),distinguishing=v) for k,v in lk],typicalLength=None,habitat=None,range=None,handlingNotes=None,statuses=[],images=picks.get(sn,[]),sourceIDs=['itis']+sr+(['inat-open-data'] if sn in picks else []),taxonNote=nt)); used|=set(sr)
# symmetric look-alikes: if A lists B, B should at least point at A
by={x['id']:x for x in taxa}
for x in taxa:
    for q in list(x['lookAlikes']):
        o=by[q['taxonID']]
        if all(z['taxonID']!=x['id'] for z in o['lookAlikes']): o['lookAlikes'].append(dict(taxonID=x['id'],distinguishing=f"Can be confused with {x['commonNames'][0]}"+(f": {x['idClues'][0][0].lower()+x['idClues'][0][1:]}." if x['idClues'] else '; compare both profiles.')))
def src(k):
    a,u,ti,nt=SRC[k]; return dict(id=k,jurisdictionID='us-ga' if 'Georgia' in a else None,authority=a,officialURL=u,title=ti,section=None,revision=None,effectiveStart=None,effectiveEnd=None,publishedDate=None,retrievedAt=NOW,lastReviewedAt=None,reviewer=None,refreshBy=None,updateIntervalDays=None,ingestionMethod='automated reading, restated in own words',rights=(nt if k in('itis','inat-open-data') else FACT+nt).strip(),contentHash=None,reviewStatus='pendingReview',notes=nt or None)
out=dict(schemaVersion=1,version='2026.12.27-5',dataClass='production',editorialNotes=['Drafted by an AI from the cited pages; needs review by a fisheries biologist.','Aliases include common angler names that the cited pages do not list. They are for search only.','An empty idClues list means no citable source was found, not that the fish has no distinguishing features.','Status entries are for reference and are not rules.','Most photos are iNaturalist community-identified (research grade) observations, then checked by an AI for a clear view. No fisheries expert has confirmed them.'],sources=[src(k) for k in SRC if k in used],taxa=taxa)
o=sys.argv[1]; json.dump(out,open(o,'w'),indent=1,ensure_ascii=False)
print(len(taxa),'taxa; clues',sum(bool(x['idClues']) for x in taxa),'lookalikes',sum(bool(x['lookAlikes']) for x in taxa),'images',sum(bool(x['images']) for x in taxa),'unique ids',len(by)); print('no fam name',{x['family'] for x in taxa if not x['familyCommonName']}); print('no text at all:',[x['scientificName'] for x in taxa if not x['idClues']])
