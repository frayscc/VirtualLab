"""Original VirtualLab boot image and icon. Pillow + bundled OFL Noto font."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/branding';OUT.mkdir(exist_ok=True)
def font(size):return ImageFont.truetype(str(ROOT/'assets/fonts/NotoSansSC.ttf'),size)
image=Image.new('RGB',(1024,576),'#101f2a');d=ImageDraw.Draw(image)
# A circuit loop, independent of the Godot logo or any third-party artwork.
d.rounded_rectangle((438,100,586,220),24,outline='#52dbc5',width=8)
d.line((512,100,512,80),fill='#52dbc5',width=8)
d.ellipse((492,137,532,177),outline='#eff5f3',width=5)
d.line((498,143,526,171),fill='#eff5f3',width=4);d.line((526,143,498,171),fill='#eff5f3',width=4)
d.text((512,298),'VirtualLab',font=font(72),fill='#eff5f3',anchor='mm')
d.text((512,369),'三维物理实验室',font=font(28),fill='#9ab5bf',anchor='mm')
d.text((512,474),'fray@SMS',font=font(22),fill='#52dbc5',anchor='mm')
image.save(OUT/'boot.png',optimize=True)
icon=Image.new('RGBA',(256,256),'#101f2a');d=ImageDraw.Draw(icon)
d.rounded_rectangle((34,42,222,218),32,outline='#52dbc5',width=12)
d.ellipse((84,90,172,178),outline='#eff5f3',width=9)
d.line((98,104,158,164),fill='#eff5f3',width=8);d.line((158,104,98,164),fill='#eff5f3',width=8)
icon.save(OUT/'icon.png',optimize=True)
