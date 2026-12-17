# Generates crash.ico: an original wooden-crate icon with an orange "C" (no copyrighted artwork).
from PIL import Image, ImageDraw, ImageFont
def draw(n):
    S=n*4; im=Image.new('RGBA',(S,S),(0,0,0,0)); d=ImageDraw.Draw(im); m=S//16
    d.rounded_rectangle([m,m,S-m,S-m],S//10,fill=(150,92,40),outline=(70,38,14),width=S//32)
    for i in range(1,4):  # planks
        y=m+i*(S-2*m)//4; d.line([m,y,S-m,y],fill=(90,52,22),width=S//64)
    b=S//9; d.rectangle([m,m,S-m,m+b],fill=(110,66,28)); d.rectangle([m,S-m-b,S-m,S-m],fill=(110,66,28))
    d.rectangle([m,m,m+b,S-m],fill=(110,66,28)); d.rectangle([S-m-b,m,S-m,S-m],fill=(110,66,28))
    d.line([m,m,S-m,S-m],fill=(110,66,28),width=b//2); d.line([S-m,m,m,S-m],fill=(110,66,28),width=b//2)
    c=S//2; r=S//4
    d.ellipse([c-r,c-r,c+r,c+r],fill=(255,130,0),outline=(40,20,5),width=S//28)
    try: f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',int(S*0.34))
    except: f=ImageFont.load_default()
    d.text((c,c),'C',font=f,fill=(255,255,255),anchor='mm',stroke_width=S//64,stroke_fill=(40,20,5))
    return im.resize((n,n),Image.LANCZOS)
big=draw(256); big.save('crash.ico',sizes=[(s,s) for s in (16,32,48,64,128,256)])
big.save('crash.png')
