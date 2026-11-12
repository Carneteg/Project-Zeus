def sla_ihop(intervall):
    ut = []
    for start, slut in sorted(intervall):
        if ut and start <= ut[-1][1]:
            ut[-1] = (ut[-1][0], max(ut[-1][1], slut))
        else:
            ut.append((start, slut))
    return ut
