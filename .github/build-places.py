# L ma7allet: Overture Maps (free, bala key) + OpenStreetMap. Byetla3 assets/places.tsv
import json, urllib.request, re, unicodedata, collections, duckdb
UA={'user-agent':'FeyyeOusal (github.com/zaitounali989-blip/feyye-ousal-)'}
get=lambda u: urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=300).read()
P=lambda *a: print('G>',*a,flush=True)
open('lb.pbf','wb').write(get('https://download.geofabrik.de/asia/lebanon-latest.osm.pbf'))
c=duckdb.connect(); c.execute("install httpfs;load httpfs;install spatial;load spatial;set s3_region='us-west-2'")
c.execute("create table osm as select kind,tags,lat,lon from ST_ReadOSM('lb.pbf') where tags is not null and map_contains(tags,'name')")
P(c.sql("select count(*) from osm").fetchall())
rel=sorted(re.findall(r'<Prefix>release/([^<]+)/</Prefix>',get('https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/').decode()))[-1]
rows=c.sql(f"""select names.primary, names.common::json::varchar, basic_category, taxonomy.hierarchy, confidence, addresses[1].freeform, addresses[1].locality, st_y(geometry), st_x(geometry), operating_status
from read_parquet('s3://overturemaps-us-west-2/release/{rel}/theme=places/type=place/*') where bbox.xmin between 35.05 and 36.65 and bbox.ymin between 33.04 and 34.70 and addresses[1].country='LB'""").fetchall()
def norm(s):
    s=unicodedata.normalize('NFKD',s.lower()); s=''.join(ch for ch in s if not unicodedata.combining(ch))
    return re.sub(r'[\W_]+','',s.translate(str.maketrans('أإآةىؤئ','ااااهيوي'[1:]) ))
osm=collections.defaultdict(list)
cell=lambda a,o:(round(a/.002),round(o/.002))
for (t,a,o) in c.sql("select tags::json::varchar,lat,lon from osm where kind='node'").fetchall():
    t=json.loads(t)
    names={norm(v) for k,v in t.items() if k in('name','name:ar','name:en','name:fr','brand')}-{''}
    osm[cell(a,o)].append((names,a,o))
def twin(n,a,o):
    x,y=cell(a,o)
    for i in(-1,0,1):
        for j in(-1,0,1):
            for names,b,p in osm[(x+i,y+j)]:
                for m in names:
                    if m==n or (min(len(m),len(n))>=5 and (m in n or n in m)): return b,p
cats=collections.Counter(); out=[]; st_=collections.Counter()
for n,common,cat,h,conf,addr,loc,a,o,status in rows:
    st_[status]+=1
    if not n or (conf or 0)<.5 or status in('permanently_closed','temporarily_closed'): continue
    n=' '.join(n.split())[:70]; k=norm(n)
    if len(k)<2 or re.fullmatch(r'\d+',k): continue
    cats[(cat,'/'.join((h or [])[:2]))]+=1
    t=twin(k,a,o)
    if t: a,o=t
    alt=''
    if common:
        for v in (json.loads(common) or {}).values() if common.startswith('{') else []:
            if norm(v)!=k: alt=v; break
    clean=lambda s:' '.join((s or '').replace('\t',' ').split()).strip(' ,-،')
    out.append((n,clean(alt),clean(addr)[:50],clean(loc)[:30],cat or '',(h or [''])[0],a,o,conf,1 if t else 0))
seen={}; 
for r in sorted(out,key=lambda r:-r[8]):
    k=norm(r[0]); 
    if any(abs(r[6]-q[6])<.0015 and abs(r[7]-q[7])<.0015 for q in seen.get(k,[])): continue
    seen.setdefault(k,[]).append(r)
out=sorted((r for v in seen.values() for r in v),key=lambda r:-r[8])
P('status',st_); P('kept',len(out),'twins',sum(r[9] for r in out)); P('cats',[(k,v) for k,v in cats.most_common(170)])

ICON=[('fast_food_restaurant food_truck_stand','fast_food'),('coffee_shop cafe casual_eatery lounge smoothie_juice_bar','cafe'),('bar dance_club winery brewery distillery','bar'),
('restaurant food_and_drink','restaurant'),('hotel lodging resort private_lodging bed_and_breakfast campground','lodging'),('gas_station','fuel'),
('hospital emergency_department','hospital'),('dental_clinic','dentist'),('pharmacy_and_drug_store','pharmacy'),('bank_or_credit_union atm financial_service','bank'),
('fashion_and_apparel_store','clothing_store'),('food_and_beverage_store convenience_store farmers_market warehouse_club_store','grocery'),('flowers_and_gifts_store','gift'),
('personal_or_beauty_service personal_care_and_beauty_store','hairdresser'),('muslim_place_of_worship','religious_muslim'),('christian_place_of_worship','religious_christian'),
('college_university campus_building','college'),('library','library'),('auto_dealer automotive_service vehicle_dealer vehicle_service vehicle_parts_store','car'),('embassy','embassy'),
('government_office government_department courthouse','town_hall'),('museum historic_site','museum'),('police_station','police'),('fire_station','fire_station'),('park playground','park'),
('parking','parking'),('movie_theater','cinema'),('theatre_venue','theatre'),('music_venue','music'),('swimming_pool','swimming'),('stadium_arena','stadium'),('laundry_service','laundry'),
('animal_or_pet_service animal_and_pet_store','veterinary'),('art_gallery','art_gallery'),('manufacturer','industry'),('airport','airport')]
ICON={k:v for ks,v in ICON for k in ks.split()}
GROUP={'food_and_drink':'restaurant','shopping':'shop','health_care':'doctors','education':'school','lodging':'lodging'}
# Ktir amken 3a nafs l no2ta: ya3ne wast l dayaa, mesh l 3enwen. Mnel2iha bel ba7es bas ma mnersoma.
key=lambda r:(round(r[6],4),round(r[7],4))
stack=collections.Counter(key(r) for r in out); tidy=re.compile(r'[\u200e\u200f\t]')
n=collections.Counter()
with open('assets/places.tsv','w',encoding='utf8') as f:
    for name,alt,addr,loc,cat,top,a,o,conf,twin_ in out:
        if cat=='military_site': continue
        land=top=='geographic_entities'
        rough=stack[key((0,)*6+(a,o))]>=8 and not twin_
        flag=2 if rough else 1 if conf>=.6 and not twin_ and not land else 0
        n[flag]+=1
        where=' · '.join(dict.fromkeys(x for x in (addr,loc) if x))
        f.write('\t'.join([tidy.sub('',name),tidy.sub('',alt),tidy.sub('',where),ICON.get(cat) or GROUP.get(top) or 'commercial',f'{a:.5f}',f'{o:.5f}',str(flag)])+'\n')
P('flags',n)
