10 rem c64 uhr - segmentziffern (hh:mm)
20 dim p(10,4),xp(5)
30 for d=0 to 10:for r=0 to 4:read p(d,r):next r,d
40 for k=1 to 5:read xp(k):next k
50 poke 53280,0:poke 53281,0:print chr$(147)
60 print "zeit eingeben (hhmmss):"
70 input t$:ti$=t$
80 print chr$(147):l$=""
90 t$=ti$:if t$=l$ then 90
100 l$=t$:gosub 200:goto 90
200 p1=1:s=val(right$(t$,1)):cc=0:if s-2*int(s/2)=0 then cc=1
210 for k=1 to 5
220 if k=3 then d=10:co=cc:goto 250
230 d=val(mid$(t$,p1,1)):p1=p1+1:co=1
250 x0=xp(k):gosub 300
260 next k:return
300 for r=0 to 4:v=p(d,r):m=4
310 for c=0 to 2
320 sc=1024+(10+r)*40+x0+c
330 if (v and m)=0 then poke sc,32:goto 340
335 poke sc,160:poke sc+54272,co
340 m=m/2:next c:next r:return
400 data 7,5,5,5,7
410 data 2,6,2,2,7
420 data 7,1,7,4,7
430 data 7,1,7,1,7
440 data 5,5,7,1,1
450 data 7,4,7,1,7
460 data 7,4,7,5,7
470 data 7,1,1,1,1
480 data 7,5,7,5,7
490 data 7,5,7,1,7
500 data 0,2,0,2,0
510 data 11,15,19,22,26
