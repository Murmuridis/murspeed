import cairocffi as cairo, math, random, sys
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen

FONT = TTFont('/tmp/fonts/Cinzel-SemiBold.ttf')
GS = FONT.getGlyphSet(); CMAP = FONT.getBestCmap(); UPM = FONT['head'].unitsPerEm

def hexc(h, a=1.0):
    h = h.lstrip('#'); return (int(h[0:2],16)/255, int(h[2:4],16)/255, int(h[4:6],16)/255, a)

class CairoPen(BasePen):
    def __init__(self, gs, ctx, sx, sy, ox, oy):
        super().__init__(gs); self.c=ctx; self.sx=sx; self.sy=sy; self.ox=ox; self.oy=oy
    def P(self,p): return (self.ox+p[0]*self.sx, self.oy-p[1]*self.sy)
    def _moveTo(self,p): self.c.move_to(*self.P(p))
    def _lineTo(self,p): self.c.line_to(*self.P(p))
    def _curveToOne(self,a,b,p): self.c.curve_to(*self.P(a),*self.P(b),*self.P(p))
    def _closePath(self): self.c.close_path()

def letter_path(ctx, ch, cx, cy, size):
    g = GS[CMAP[ord(ch)]]; s = size/UPM
    # габариты буквы для центрирования
    from fontTools.pens.boundsPen import BoundsPen
    bp = BoundsPen(GS); g.draw(bp); x0,y0,x1,y1 = bp.bounds
    ox = cx - (x0+x1)/2*s; oy = cy + (y0+y1)/2*s
    g.draw(CairoPen(GS, ctx, s, s, ox, oy))

def glow(ctx, x, y, r, col, a, sy=1.0):
    ctx.save(); ctx.translate(x,y); ctx.scale(1,sy)
    g = cairo.RadialGradient(0,0,0,0,0,r)
    c = hexc(col); g.add_color_stop_rgba(0,c[0],c[1],c[2],a); g.add_color_stop_rgba(1,c[0],c[1],c[2],0)
    ctx.set_source(g); ctx.arc(0,0,r,0,2*math.pi); ctx.fill(); ctx.restore()

def pine(ctx, x, base, h, w, col=(0.02,0.04,0.06,1)):
    ctx.set_source_rgba(*col)
    tiers=4
    for i in range(tiers):
        yb = base - h*(0.12+i*0.21); ww = w*(1-i*0.2)
        ctx.move_to(x-ww/2, yb); ctx.line_to(x, yb - h*0.36); ctx.line_to(x+ww/2, yb); ctx.close_path(); ctx.fill()
    ctx.rectangle(x-w*0.04, base-h*0.14, w*0.08, h*0.14); ctx.fill()

def hills(ctx, pts, base, col):
    ctx.move_to(pts[0][0], base)
    for x,y in pts: ctx.line_to(x,y)
    ctx.line_to(pts[-1][0], base); ctx.close_path(); ctx.set_source_rgba(*col); ctx.fill()


def ridge(ctx, u, x0, x1, y, amp, seed, col, depth, peaks=3, edge=0.0):
    """Мягкий гребень холма: заливка уходит в прозрачность вниз, края опускаются."""
    rnd=random.Random(seed); ph=[rnd.uniform(0,6.28) for _ in range(3)]
    N=80; pts=[]
    for i in range(N+1):
        t=i/N
        w=0.55*math.sin(t*math.pi*peaks+ph[0])+0.3*math.sin(t*math.pi*peaks*1.9+ph[1])+0.15*math.sin(t*math.pi*peaks*3.1+ph[2])
        e=min(1,min(t,1-t)/0.22) if edge else 1
        pts.append(((x0+(x1-x0)*t)*u,(y-amp*(0.5+0.5*w)*e+(1-e)*edge)*u))
    ctx.new_path(); ctx.move_to(pts[0][0],(y+depth)*u)
    for p in pts: ctx.line_to(*p)
    ctx.line_to(pts[-1][0],(y+depth)*u); ctx.close_path()
    lg=cairo.LinearGradient(0,(y-amp)*u,0,(y+depth)*u)
    lg.add_color_stop_rgba(0,*col,1); lg.add_color_stop_rgba(0.48,*col,1); lg.add_color_stop_rgba(1,*col,0)
    if edge:
        ctx.save(); ctx.clip()
        mask=cairo.LinearGradient(x0*u,0,x1*u,0)
        for st,al in ((0,0),(0.2,1),(0.8,1),(1,0)): mask.add_color_stop_rgba(st,0,0,0,al)
        ctx.push_group(); ctx.set_source(lg); ctx.paint(); ctx.pop_group_to_source(); ctx.mask(mask); ctx.restore()
    else:
        ctx.set_source(lg); ctx.fill()

def cloud(ctx, u, x, y, w, seed, top, bot, a):
    """Облако: слитые круги с плоским низом и подсветкой снизу."""
    rnd=random.Random(seed); n=7
    ctx.new_path()
    for i in range(n):
        t=i/(n-1); r=w*(0.10+0.11*math.sin(t*math.pi))*rnd.uniform(0.8,1.2)
        cx=(x-w/2+w*t)*u; cy=(y-r*0.35)*u
        ctx.new_sub_path(); ctx.arc(cx,cy,r*u,0,2*math.pi)
    ctx.save(); ctx.clip()
    ctx.rectangle((x-w)*u,(y-w)*u,2*w*u,w*u); ctx.clip()
    lg=cairo.LinearGradient(0,(y-w*0.26)*u,0,y*u)
    lg.add_color_stop_rgba(0,*top,a*0.75); lg.add_color_stop_rgba(1,*bot,a)
    mask=cairo.LinearGradient((x-w*0.62)*u,0,(x+w*0.62)*u,0)
    for st,al in ((0,0),(0.28,1),(0.72,1),(1,0)): mask.add_color_stop_rgba(st,0,0,0,al)
    ctx.push_group(); ctx.set_source(lg); ctx.paint(); ctx.pop_group_to_source(); ctx.mask(mask)
    ctx.restore()

def fir(ctx, u, x, base, h, seed, col=(0.012,0.03,0.045)):
    """Ель с рваными ветвями."""
    rnd=random.Random(seed); lv=9; L=[]; Rr=[]
    for i in range(lv):
        t=(i+1)/lv; y=base-h*(1-t)*0.98; w=h*0.24*t**0.85*rnd.uniform(0.86,1.12)
        L.append((x-w,y+h*0.022)); L.append((x-w*0.48,y-h*0.004))
        w2=h*0.24*t**0.85*rnd.uniform(0.86,1.12)
        Rr.append((x+w2,y+h*0.022)); Rr.append((x+w2*0.48,y-h*0.004))
    ctx.new_path(); ctx.move_to(x*u,(base-h)*u)
    for p in Rr: ctx.line_to(p[0]*u,p[1]*u)
    ctx.line_to(x*u,(base+0.01)*u)
    for p in reversed(L): ctx.line_to(p[0]*u,p[1]*u)
    ctx.close_path(); ctx.set_source_rgba(*col,1); ctx.fill()

def aurora(ctx, u, k, x0=0.17, x1=0.83, n=120):
    rnd=random.Random(11)
    for i in range(n):
        t=i/(n-1); x=x0+(x1-x0)*t; env=math.sin(t*math.pi)**1.1
        wave=0.5+0.5*math.sin(t*17+1.2*math.sin(t*5))
        bot=0.335-0.05*abs(t-0.5)*2+0.012*math.sin(t*9)
        top=bot-(0.15+0.10*wave)*(0.55+0.45*env)
        c=hexc('#19E3B6'); d=hexc('#00D4FF')
        m=0.5+0.5*math.sin(t*6+2); c=[c[j]*(1-0.45*m)+d[j]*0.45*m for j in range(3)]
        al=k*env*(0.07+0.15*wave)
        lg=cairo.LinearGradient(0,top*u,0,(bot+0.03)*u)
        lg.add_color_stop_rgba(0,*c,0); lg.add_color_stop_rgba(0.45,*c,al*0.45); lg.add_color_stop_rgba(0.82,*c,al); lg.add_color_stop_rgba(1,*c,0)
        ctx.set_source(lg); w=(x1-x0)/n*2.6
        ctx.rectangle((x-w/2)*u,top*u,w*u,(bot+0.03-top)*u); ctx.fill()

def draw(ctx, S, variant='main', letters=True, active=None):
    u=S; R=0.22*u; m=0.004*u
    def rr():
        a,b=m,u-m
        ctx.new_path(); ctx.arc(a+R,a+R,R,math.pi,1.5*math.pi); ctx.arc(b-R,a+R,R,1.5*math.pi,0); ctx.arc(b-R,b-R,R,0,0.5*math.pi); ctx.arc(a+R,b-R,R,0.5*math.pi,math.pi); ctx.close_path()
    minimal=variant=='minimal'; forest=variant=='forest'; compact=variant=='compact'
    rr(); ctx.save(); ctx.clip()
    g=cairo.LinearGradient(0,0,0,u); g.add_color_stop_rgb(0,*hexc('#0A0F18')[:3]); g.add_color_stop_rgb(1,*hexc('#060A11')[:3]); ctx.set_source(g); ctx.paint()
    rnd=random.Random(7)
    if not (minimal or compact):
        for _ in range(46):
            ctx.set_source_rgba(0.85,0.93,1,rnd.uniform(0.12,0.55)); ctx.new_path(); ctx.arc(rnd.uniform(0.07,0.93)*u,rnd.uniform(0.04,0.33)*u,u*rnd.uniform(0.0009,0.0022),0,2*math.pi); ctx.fill()
    k=0.6 if minimal else 1.0
    # N — сияние и лес
    glow(ctx,0.5*u,0.29*u,0.36*u,'#19E3B6',0.30*k,0.48)
    glow(ctx,0.5*u,0.33*u,0.24*u,'#00D4FF',0.22*k,0.42)
    if not minimal:
        aurora(ctx,u,1.0,*((0.10,0.90) if forest else (0.17,0.83)))
        glow(ctx,0.5*u,0.345*u,0.26*u,'#7FF5E0',0.38,0.20)
        if forest:
            T=[(0.13+0.74*i/16, 0.075+0.05*((i*7)%5)/4) for i in range(17)]
        elif compact:
            T=[(0.36,0.10),(0.43,0.135),(0.57,0.13),(0.64,0.095)]
        else:
            T=[(0.335,0.075),(0.39,0.13),(0.445,0.085),(0.50,0.10),(0.555,0.125),(0.61,0.08),(0.655,0.06)]
        ridge(ctx,u,0.06 if forest else 0.18,0.94 if forest else 0.82,0.392,0.012,4,(0.012,0.03,0.045),0.06,2,edge=0.02)
        for i,(x,h) in enumerate(T): fir(ctx,u,x,0.392,h,i+20)
        glow(ctx,0.5*u,0.392*u,0.30*u,'#8FD9E8',0.13,0.10)
    # W — закат
    glow(ctx,0.24*u,0.555*u,0.25*u,'#FF6A2A',0.42*k,0.52)
    glow(ctx,0.19*u,0.48*u,0.22*u,'#B8325F',0.30*k,0.50)
    if not minimal:
        if not compact:
            cloud(ctx,u,0.15,0.445,0.20,3,(0.30,0.09,0.15),(0.66,0.24,0.22),0.75)
            cloud(ctx,u,0.32,0.475,0.17,5,(0.32,0.10,0.14),(0.74,0.30,0.20),0.70)
            cloud(ctx,u,0.10,0.550,0.17,8,(0.52,0.18,0.18),(0.95,0.45,0.22),0.75)
            cloud(ctx,u,0.37,0.562,0.15,9,(0.50,0.18,0.16),(0.92,0.44,0.20),0.65)
        glow(ctx,0.255*u,0.575*u,0.10*u,'#FFB347',0.85,0.62)
        ctx.new_path(); ctx.arc(0.255*u,0.578*u,0.026*u,0,2*math.pi); ctx.set_source_rgba(1,0.80,0.48,1); ctx.fill()
        ridge(ctx,u,0.02,0.46,0.592,0.030,6,(0.075,0.030,0.045),0.085,3,edge=0.012)
    # E — восход
    glow(ctx,0.745*u,0.555*u,0.25*u,'#FF8A00',0.50*k,0.52)
    glow(ctx,0.745*u,0.56*u,0.14*u,'#FFD37A',0.34*k,0.70)
    if not minimal:
        if not compact:
            cloud(ctx,u,0.63,0.560,0.15,12,(0.45,0.20,0.07),(0.98,0.58,0.18),0.55)
            cloud(ctx,u,0.87,0.572,0.14,13,(0.45,0.20,0.07),(0.98,0.58,0.18),0.50)
        sg=cairo.RadialGradient(0.735*u,0.565*u,0,0.735*u,0.565*u,0.046*u); sg.add_color_stop_rgb(0,1,0.97,0.84); sg.add_color_stop_rgb(1,*hexc('#FFD37A')[:3])
        ctx.new_path(); ctx.arc(0.735*u,0.565*u,0.046*u,0,2*math.pi); ctx.set_source(sg); ctx.fill()
        ridge(ctx,u,0.54,0.98,0.590,0.020,15,(0.070,0.040,0.022),0.085,3,edge=0.012)
        lg=cairo.LinearGradient(0.58*u,0,0.90*u,0)
        for st,al in ((0,0),(0.5,0.65),(1,0)): lg.add_color_stop_rgba(st,1,0.62,0.18,al)
        ctx.set_source(lg); ctx.rectangle(0.58*u,0.6135*u,0.32*u,0.0028*u); ctx.fill()
    # S — холодные холмы
    glow(ctx,0.5*u,0.845*u,0.36*u,'#3F8FE0',0.42*k,0.40)
    glow(ctx,0.5*u,0.865*u,0.22*u,'#9CCBFF',0.26*k,0.34)
    if not minimal:
        ridge(ctx,u,0.03,0.97,0.885,0.050,31,(0.075,0.150,0.245),0.10,3,edge=0.03)
        if forest:
            for i in range(13): fir(ctx,u,0.14+0.72*i/12,0.915,0.040+0.022*((i*5)%4)/3,i+60,(0.02,0.05,0.09))
        glow(ctx,0.5*u,0.90*u,0.26*u,'#7FB4F0',0.16,0.12)
        ridge(ctx,u,0.0,1.0,0.925,0.034,44,(0.025,0.055,0.100),0.12,4,edge=0.02)
    ctx.restore()
    rr(); ctx.set_source_rgba(0.50,0.62,0.80,0.42); ctx.set_line_width(max(1.0,u*0.004)); ctx.stroke()
    if letters: draw_letters(ctx,u,active,compact or minimal)

LETTERS={'N':(0.5,0.145,0.125),'W':(0.165,0.475,0.115),'E':(0.865,0.475,0.115),'S':(0.5,0.755,0.115)}
LETTERS_BIG={'N':(0.5,0.150,0.155),'W':(0.185,0.465,0.145),'E':(0.845,0.465,0.145),'S':(0.5,0.750,0.145)}
TINT={'N':'#D8FFF6','E':'#FFF0D0','W':'#FFE6D6','S':'#DCEBFF'}
GLOW={'N':'#19E3B6','E':'#FFD37A','W':'#FF8A00','S':'#00D4FF'}
CAP=FONT['OS/2'].sCapHeight/UPM
def draw_letters(ctx,u,active=None,big=False):
    # размеры заданы высотой прописной буквы
    for ch,(x,y,cap) in (LETTERS_BIG if big else LETTERS).items():
        glow(ctx,x*u,y*u,cap*u*1.15,GLOW[ch],0.55 if active==ch else 0.16)
        ctx.new_path(); letter_path(ctx,ch,x*u,y*u,cap*u/CAP)
        t=hexc(TINT[ch]); lg=cairo.LinearGradient(0,(y-cap/2)*u,0,(y+cap/2)*u)
        lg.add_color_stop_rgba(0,1,1,1,1); lg.add_color_stop_rgba(1,t[0],t[1],t[2],1); ctx.set_source(lg); ctx.fill()

def render(path, S, variant, letters=True, fmt='png', active=None):
    if fmt=='svg':
        surf=cairo.SVGSurface(path,S,S)
    else:
        surf=cairo.ImageSurface(cairo.FORMAT_ARGB32,S,S)
    ctx=cairo.Context(surf); ctx.set_antialias(cairo.ANTIALIAS_BEST)
    draw(ctx,S,variant,letters,active)
    if fmt=='png': surf.write_to_png(path)
    surf.finish()

if __name__=='__main__':
    import os
    out='/tmp/fa/out'; os.makedirs(out,exist_ok=True)
    names={'main':'01_Forest_Aurora','compact':'02_Compact','forest':'03_Forest','minimal':'04_Minimal'}
    for v,n in names.items():
        for S in (1024,512,256):
            render(f'{out}/{n}_{S}.png',S,v)
        render(f'{out}/{n}.svg',1024,v,fmt='svg')
    # слои для приложения: пейзаж без букв и буквы по отдельности
    A='/home/claude/murspeed/assets/xv'
    for v in names: render(f'{A}/fa_{v}.png',512,v,letters=False)
    for tag,L in (('n',LETTERS),('b',LETTERS_BIG)):
        for ch,(x,y,cap) in L.items():
            P=int(round(cap*1.9*512)); sf=cairo.ImageSurface(cairo.FORMAT_ARGB32,P,P); c=cairo.Context(sf)
            c.new_path(); letter_path(c,ch,P/2,P/2,cap*512/CAP); t=hexc(TINT[ch])
            lg=cairo.LinearGradient(0,P/2-cap*256,0,P/2+cap*256); lg.add_color_stop_rgba(0,1,1,1,1); lg.add_color_stop_rgba(1,t[0],t[1],t[2],1)
            c.set_source(lg); c.fill(); sf.write_to_png(f'{A}/fa_{tag}_{ch}.png')
