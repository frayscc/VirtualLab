"""Original 2K labels and PBR detail maps; Pillow 11.3.0, bundled OFL Noto font.
No pixels are sampled from merchant photographs. Run before Blender model builder.
"""
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math
import random
import json

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/textures/equipment'
OUT.mkdir(parents=True, exist_ok=True)
FONT = ROOT / 'assets/fonts/NotoSansSC.ttf'


def font(size):
    face = ImageFont.truetype(str(FONT), size)
    face.set_variation_by_axes([500])
    return face


def label(draw, xy, value, size, fill='#161b1b'):
    draw.text(xy, value, font=font(size), fill=fill, anchor='mm')


for kind, unit, outer, inner in [
    ('ammeter', 'A', ['-1','0','1','2','3'], ['-0.2','0','0.2','0.4','0.6']),
    ('voltmeter', 'V', ['-5','0','5','10','15'], ['-1','0','1','2','3']),
]:
    image=Image.new('RGB',(2048,2048),'#f1f3ec'); d=ImageDraw.Draw(image)
    d.rectangle((28,28,2020,2020),outline='#a4aaa7',width=3)
    spec=json.loads((ROOT/'assets/models/meter_scale.json').read_text())
    # Map a physical circle to the non-square face; same pivot/angles as the needle.
    centre=(1024,(spec['face_center_y']+spec['height']/2-spec['pivot_y'])/spec['height']*2048)
    def polar(radius, degrees):
        angle=math.radians(degrees)
        return (centre[0]+radius/spec['width']*2048*math.cos(angle),
                centre[1]-radius/spec['height']*2048*math.sin(angle))
    angles=[spec['zero_degrees']-i*spec['sweep_degrees']/3 for i in [-1,0,1,2,3]]
    # One physical set of divisions serves both ranges; two rows of numbers.
    for i in range(-spec['negative_intervals'],spec['positive_intervals']+1):
        angle=spec['zero_degrees']-i*spec['sweep_degrees']/spec['positive_intervals']
        length=.0027 if i%10==0 else .0016 if i%5==0 else .0010
        d.line((polar(.042,angle),polar(.042-length,angle)),fill='#111817',width=10 if i%10==0 else 7)
    for values, number_radius in [(outer,.047),(inner,.035)]:
        for angle, value in zip(angles,values):
            label(d,polar(number_radius,angle),value,78)
    label(d,(1050,1150),unit,230)
    d.line((960,1280,1150,1280),fill='#111817',width=12)
    label(d,(275,1410),'J0407' if unit=='A' else 'J0408',56)
    label(d,(1690,1410),'DC  ☆ 2.5',62)
    label(d,(1030,1900),'VirtualLab  教学仪表',52)
    image.save(OUT/(kind+'_dial.png'),optimize=True)
    plate=Image.new('RGB',(2048,512),'#182568'); d=ImageDraw.Draw(plate)
    d.rounded_rectangle((12,12,2036,500),32,outline='#e9edee',width=12)
    values=['−','0.6 A','3 A'] if unit=='A' else ['−','3 V','15 V']
    for x,value in zip([310,1024,1730],values): label(d,(x,370),value,130,'#f4f2e9')
    plate.save(OUT/(kind+'_plate.png'),optimize=True)

# Centre-zero galvanometer: 60 equal divisions, 10 microampere per division.
spec=json.loads((ROOT/'assets/models/meter_scale.json').read_text())
image=Image.new('RGB',(2048,2048),'#f1f3ec');d=ImageDraw.Draw(image)
centre=(1024,(spec['face_center_y']+spec['height']/2-spec['pivot_y'])/spec['height']*2048)
for index in range(-30,31):
    angle=90-index*2
    length=.0027 if index%10==0 else .0016 if index%5==0 else .0010
    d.line((polar(.042,angle),polar(.042-length,angle)),fill='#111817',width=10 if index%10==0 else 7)
for index in range(-30,31,10):label(d,polar(.044,90-index*2),str(index*10),68)
label(d,(1050,1150),'G',230);label(d,(1100,1410),'µA',78)
label(d,(275,1410),'J0409',56);label(d,(1030,1900),'VirtualLab',52)
image.save(OUT/'galvanometer_dial.png',optimize=True)
plate=Image.new('RGB',(2048,512),'#182568');d=ImageDraw.Draw(plate)
d.rounded_rectangle((12,12,2036,500),32,outline='#e9edee',width=12)
for x,value in zip([310,1024,1730],['−','G₀','G₁']):label(d,(x,370),value,130,'#f4f2e9')
plate.save(OUT/'galvanometer_plate.png',optimize=True)

image=Image.new('RGB',(2048,1024),'#263039');d=ImageDraw.Draw(image)
# Body print is now upward-facing geometry in the model; keep the wrap plain.
image.save(OUT/'battery_wrap.png',optimize=True)
for name,value in [('resistor_label','定值电阻   10Ω   1A'),('rheostat_label','滑动变阻器\n20Ω   2A')]:
    image=Image.new('RGB',(2048,768),'#efeee3');d=ImageDraw.Draw(image)
    d.rounded_rectangle((25,25,2023,743),90,outline='#b9b7ad',width=12)
    lines=value.split('\n')
    for i,line in enumerate(lines):label(d,(1024,384+(i-(len(lines)-1)/2)*270),line,180)
    image.save(OUT/(name+'.png'),optimize=True)

# Deterministic subtle moulded ABS surface maps; normals encoded in tangent space.
rng=random.Random(7047)
size=1024
normal=Image.new('RGB',(size,size)); rough=Image.new('RGB',(size,size))
np=normal.load();rp=rough.load()
for y in range(size):
    for x in range(size):
        np[x,y]=(128+rng.randrange(-5,6),128+rng.randrange(-5,6),254)
        r=190+rng.randrange(-12,13);rp[x,y]=(r,r,r)
normal.save(OUT/'abs_normal.png',optimize=True)
rough.save(OUT/'abs_roughness.png',optimize=True)
print('Generated original 2K dial, plate and label textures; 1K ABS PBR maps:',OUT)
