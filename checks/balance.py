import random, statistics, heapq
r = random.Random(221226)
def die(n):
    return r.randint(1,n)
def fight(n,uptime):
    hp = (0,130,260,390,520,650)[n]
    heroes = [(0,i,k) for i,k in enumerate(('fighter','wizard','rogue','cleric','wizard')[:n])]
    sneak_next = 0
    while hp>0:
        now,i,k = heapq.heappop(heroes)
        heapq.heappush(heroes,(now+dict(fighter=12,wizard=16,rogue=14,cleric=15)[k],i,k))
        if r.random() >= uptime: continue
        if k=='cleric':
            if die(20)+2<15: hp-=die(8)+die(8)
            continue
        d=die(20)
        if d+7<16: continue
        count=2 if d==20 else 1
        if k=='fighter': hp-=4+sum(die(8) for _ in range(count))
        elif k=='wizard': hp-=sum(die(10) for _ in range(2*count))
        else:
            hp-=4+sum(die(6) for _ in range(count))
            if now>=sneak_next and r.random()<0.6:
                sneak_next=now+60
                hp-=sum(die(6) for _ in range(3*count))
    return now/10
for n in (4,5):
    for u in (.35, .55, .75, 1):
        data = [fight(n,u) for trial in range(5000)]
        q=statistics.quantiles(data,n=10)
        print(n,u, q[0],statistics.median(data),q[-1],sum(x>90 for x in data)/50)
