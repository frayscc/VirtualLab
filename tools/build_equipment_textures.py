"""Original 2K labels and PBR detail maps; Pillow 11.3.0, bundled OFL Noto font.
No pixels are sampled from merchant photographs. Run before Blender model builder.
"""
from PIL import Image, ImageDraw, ImageFont
from pathlib import Path
import math
import random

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
    centre=(1024,1690)
    # Negative sector plus 0..full scale. Pointer zero is at 112 degrees.
    angles=[136,112,88,64,40]
    for radius, values, number_radius in [(1120,outer,1270),(970,inner,845)]:
        for i in range(81):
            angle=math.radians(136-i*1.2)
            length=72 if i%20==0 else 43 if i%5==0 else 25
            a=(centre[0]+radius*math.cos(angle),centre[1]-radius*math.sin(angle))
            b=(centre[0]+(radius-length)*math.cos(angle),centre[1]-(radius-length)*math.sin(angle))
            d.line((a,b),fill='#111817',width=10 if length==72 else 7)
        for angle, value in zip(angles,values):
            a=math.radians(angle)
            label(d,(centre[0]+number_radius*math.cos(a),centre[1]-number_radius*math.sin(a)),value,78)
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
    # Simplified printed electrical markings, separate from future simulation.
    d.line((160,170,1880,170),fill='#e6e9eb',width=4)
    for x in [540,1240]:
        d.rectangle((x,130,x+160,205),outline='#e6e9eb',width=4)
        label(d,(x+80,83),'Ω',65,'#e6e9eb')
    plate.save(OUT/(kind+'_plate.png'),optimize=True)

image=Image.new('RGB',(2048,1024),'#111c22');d=ImageDraw.Draw(image)
d.rectangle((0,0,2047,70),fill='#e99523');d.rectangle((0,953,2047,1023),fill='#e99523')
d.rounded_rectangle((145,160,880,860),80,fill='#16467b')
label(d,(500,390),'1.5 V',150,'#f1eee5');label(d,(500,600),'R20 · D',100,'#f1eee5')
label(d,(1460,290),'VIRTUAL LAB',125,'#e99523');label(d,(1460,530),'教学干电池',100,'#efeee7')
label(d,(1460,700),'1.5V  +',110,'#efeee7')
for x in range(950,1140,10):d.line((x,720,x,880),fill='#dfded8',width=3 if x%30 else 6)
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
        r=100+rng.randrange(-10,11);rp[x,y]=(r,r,r)
normal.save(OUT/'abs_normal.png',optimize=True)
rough.save(OUT/'abs_roughness.png',optimize=True)
print('Generated original 2K dial, plate and label textures; 1K ABS PBR maps:',OUT)
