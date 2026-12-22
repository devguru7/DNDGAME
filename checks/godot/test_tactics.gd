extends SceneTree
const AI = preload("res://tactics.gd")
var errors: Array[String] = []
var tested := 0

func check(got: Variant, expected: Variant, why: String) -> void:
    tested += 1
    if got != expected:
        errors.append("%s expected %s, got %s" % [why,expected,got])

func _initialize() -> void:
    var seen := [{"id":"a","distance":12,"score":4.0}]
    var memory := {"seen_tick":10,"last_point":[2,4],"focus":"a","focus_tick":10}
    var ranged := {"role":"archer"}
    var melee := {"role":"guard"}
    check(AI.decision(12,ranged,seen,{},{}).intent,"shoot","clear shot")
    check(AI.decision(12,{"role":"archer","ready":false},seen,{},{}).intent,"cover","cooldown")
    seen[0].clear = false
    check(AI.decision(12,ranged,seen,{},{}).intent,"relocate","blocked weapon")
    check(AI.decision(12,melee,seen,{},{}).intent,"approach","close distance")
    check(AI.decision(129,ranged,[],memory,{}),{"intent":"search","point":[2,4]},"last memory tick")
    check(AI.decision(130,ranged,[],memory,{}),{"intent":"return"},"memory expires")
    check(AI.decision(131,ranged,[],memory,{"noise":[3,6]}),{"intent":"investigate","point":[3,6]},"sound gives a place")
    seen[0].distance = 1.25
    check(AI.decision(12,melee,seen,{},{}).intent,"approach","wall between actors")
    seen[0].clear = true
    check(AI.decision(12,melee,seen,{},{}).intent,"swing","melee in reach")
    check(AI.decision(12,ranged,seen,{},{}).intent,"withdraw","break distance")
    check(AI.decision(12,{"order":"guard"},seen,{},{}).intent,"guard_point","do not chase outside")
    check(AI.decision(12,{"order":"hold"},seen,{},{}).intent,"hold","manual order")
    check(AI.decision(12,{"possessed":true,"committed":true},seen,{},{}).intent,"manual","one controller")
    check(AI.decision(12,{"committed":true},seen,{},{}).intent,"finish_once","one pending attack")
    check(AI.decision(12,{"ended":true,"possessed":true},seen,{},{}).intent,"stop","terminal overrides control")
    check(AI.decision(12,{"able":false},seen,{},{}).intent,"stop","out of action")
    check(AI.decision(12,melee,seen,{},{"danger":true,"safe_path":true}).intent,"evade","safe exit")
    seen.append({"id":"b","distance":1.4,"score":9.0})
    check(AI.decision(33,melee,seen,memory,{}).target,"a","stick during minimum focus")
    check(AI.decision(34,melee,seen,memory,{}).target,"b","switch to better target")
    seen[1].score = 4.3
    check(AI.decision(60,melee,seen,memory,{}).target,"a","ignore tiny improvement")
    seen[0].melee = 2
    check(AI.decision(33,melee,seen,memory,{}).target,"b","reserve another lane")
    seen[1].alive = false
    check(AI.decision(34,melee,seen,memory,{}).target,"a","only living target")
    seen[0].reachable = false
    check(AI.decision(34,melee,seen,{},{}).intent,"return","no valid path")
    check(AI.advance_phase(1,261,520,0,false,3).phase,1,"not yet")
    check(AI.advance_phase(1,260,520,0,false,3),{"phase":2,"summon":true},"health threshold")
    check(AI.advance_phase(1,509,520,1,false,3).summon,true,"mirror threshold")
    check(AI.advance_phase(2,120,520,1,false,3).summon,false,"do not respawn")
    check(AI.advance_phase(1,260,520,1,false,8),{"phase":2,"summon":false},"capacity")
    check(AI.advance_phase(1,260,520,2,true,3).summon,false,"no spawn on victory")
    if errors.is_empty():
        print("PASS tactics checks=",tested)
    for message in errors:
        print("FAIL ",message)
    quit(0 if errors.is_empty() else 1)
