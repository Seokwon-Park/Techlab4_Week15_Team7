-- JRPG Battle Stage Actor Animation Graph (BattleHero / BattleEnemy / BattleSummon)
-- Supports Melee Attack, Spell Cast, QTE Channeling, Rapid-Fire Shoot, Support/Summon,
-- Evade Roll, Guard, Hit, Death, Victory, and Party-Swap Run/Land motions!
-- + Dodge-grid Jump / Crouch (IsJumping / IsCrouching). 전투 쪽은 jrpg_action.lua의 PlayAction으로 부른다.
local Anim = "Content/Models/UAL1_Standard/UAL1_Standard_Armature_"

local function BuildAnimGraph()
    local graph = obj:CreateAnimGraph()
    local idleSeq    = graph:LoadSequence(Anim .. "Sword_Idle.anim.bin")
    local attackSeq  = graph:LoadSequence(Anim .. "Sword_Attack.anim.bin")
    local skillSeq   = graph:LoadSequence(Anim .. "Spell_Simple_Shoot.anim.bin")
    local castSeq    = graph:LoadSequence(Anim .. "Spell_Simple_Idle_Loop.anim.bin")
    local shootSeq   = graph:LoadSequence(Anim .. "Pistol_Shoot.anim.bin")
    local supportSeq = graph:LoadSequence(Anim .. "Interact.anim.bin")
    local guardSeq   = graph:LoadSequence(Anim .. "Crouch_Idle_Loop.anim.bin")
    local evadeSeq   = graph:LoadSequence(Anim .. "Roll.anim.bin")
    local runSeq     = graph:LoadSequence(Anim .. "Sprint_Loop.anim.bin")
    local landSeq    = graph:LoadSequence(Anim .. "Jump_Land.anim.bin")
    local hitSeq     = graph:LoadSequence(Anim .. "Hit_Chest.anim.bin")
    local deathSeq   = graph:LoadSequence(Anim .. "Death01.anim.bin")
    local victorySeq = graph:LoadSequence(Anim .. "Dance_Loop.anim.bin")
    local jumpSeq    = graph:LoadSequence(Anim .. "Jump_Loop.anim.bin")
    local crouchSeq  = graph:LoadSequence(Anim .. "Crouch_Idle_Loop.anim.bin")

    local idlePlayer    = graph:SequencePlayer(idleSeq, { Loop = true })
    local attackPlayer  = graph:SequencePlayer(attackSeq, { Loop = false })
    local skillPlayer   = graph:SequencePlayer(skillSeq, { Loop = false })
    local castPlayer    = graph:SequencePlayer(castSeq, { Loop = true })
    local shootPlayer   = graph:SequencePlayer(shootSeq, { Loop = false })
    local supportPlayer = graph:SequencePlayer(supportSeq, { Loop = false })
    local guardPlayer   = graph:SequencePlayer(guardSeq, { Loop = true })
    local evadePlayer   = graph:SequencePlayer(evadeSeq, { Loop = false })
    local runPlayer     = graph:SequencePlayer(runSeq, { Loop = true })
    local landPlayer    = graph:SequencePlayer(landSeq, { Loop = false })
    local hitPlayer     = graph:SequencePlayer(hitSeq, { Loop = false })
    local deathPlayer   = graph:SequencePlayer(deathSeq, { Loop = false })
    local victoryPlayer = graph:SequencePlayer(victorySeq, { Loop = true })
    local jumpPlayer    = graph:SequencePlayer(jumpSeq, { Loop = true })
    local crouchPlayer  = graph:SequencePlayer(crouchSeq, { Loop = true })

    local machine = graph:StateMachine()
    local sIdle    = machine:AddState("Idle", idlePlayer)
    local sAttack  = machine:AddState("Attack", attackPlayer, { OnExit = { Bool = "DoAttack", Value = false } })
    local sSkill   = machine:AddState("Skill", skillPlayer, { OnExit = { Bool = "DoSkill", Value = false } })
    local sCast    = machine:AddState("Cast", castPlayer)
    local sShoot   = machine:AddState("Shoot", shootPlayer, { OnExit = { Bool = "DoShoot", Value = false } })
    local sSupport = machine:AddState("Support", supportPlayer, { OnExit = { Bool = "DoSupport", Value = false } })
    local sGuard   = machine:AddState("Guard", guardPlayer)
    local sEvade   = machine:AddState("Evade", evadePlayer, { OnExit = { Bool = "DoEvade", Value = false } })
    local sRun     = machine:AddState("Run", runPlayer)
    local sLand    = machine:AddState("Land", landPlayer, { OnExit = { Bool = "DoLand", Value = false } })
    local sHit     = machine:AddState("Hit", hitPlayer, { OnExit = { Bool = "DoHit", Value = false } })
    local sDeath   = machine:AddState("Death", deathPlayer)
    local sVictory = machine:AddState("Victory", victoryPlayer)
    local sJump    = machine:AddState("Jump", jumpPlayer)
    local sCrouch  = machine:AddState("Crouch", crouchPlayer)

    -- Basic Attack & Skill
    machine:AddTransition(sIdle, sAttack, { Bool = "DoAttack", Value = true }, { Crossfade = 0.08 })
    machine:AddTransition(sAttack, sIdle, { Finished = true }, { Crossfade = 0.12 })

    machine:AddTransition(sIdle, sSkill, { Bool = "DoSkill", Value = true }, { Crossfade = 0.08 })
    machine:AddTransition(sCast, sSkill, { Bool = "DoSkill", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sSkill, sIdle, { Finished = true }, { Crossfade = 0.12 })

    -- Mage QTE Channeling Loop
    machine:AddTransition(sIdle, sCast, { Bool = "IsCasting", Value = true }, { Crossfade = 0.10 })
    machine:AddTransition(sCast, sIdle, { Bool = "IsCasting", Value = false }, { Crossfade = 0.12 })

    -- Archer Rapid-Fire Shoot
    machine:AddTransition(sIdle, sShoot, { Bool = "DoShoot", Value = true }, { Crossfade = 0.05 })
    machine:AddTransition(sShoot, sIdle, { Finished = true }, { Crossfade = 0.08 })

    -- Support / Summon Gesture
    machine:AddTransition(sIdle, sSupport, { Bool = "DoSupport", Value = true }, { Crossfade = 0.08 })
    machine:AddTransition(sSupport, sIdle, { Finished = true }, { Crossfade = 0.12 })

    -- Guard & Evade Roll
    machine:AddTransition(sIdle, sGuard, { Bool = "IsGuarding", Value = true }, { Crossfade = 0.10 })
    machine:AddTransition(sGuard, sIdle, { Bool = "IsGuarding", Value = false }, { Crossfade = 0.10 })

    machine:AddTransition(sIdle, sEvade, { Bool = "DoEvade", Value = true }, { Crossfade = 0.05 })
    machine:AddTransition(sGuard, sEvade, { Bool = "DoEvade", Value = true }, { Crossfade = 0.05 })
    machine:AddTransition(sEvade, sIdle, { Finished = true }, { Crossfade = 0.10 })

    -- Party Substitution: Swap-Out Sprint & Swap-In Sprint + Landing Pose
    machine:AddTransition(sIdle, sRun, { Bool = "IsRunning", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sGuard, sRun, { Bool = "IsRunning", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sRun, sLand, { Bool = "DoLand", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sRun, sIdle, { Bool = "IsRunning", Value = false }, { Crossfade = 0.10 })
    machine:AddTransition(sIdle, sLand, { Bool = "DoLand", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sLand, sIdle, { Finished = true }, { Crossfade = 0.10 })

    -- Dodge Grid: Jump (W) / Crouch (S) — jrpg_action.lua PlayAction이 켜고 Recenter가 끈다
    machine:AddTransition(sIdle, sJump, { Bool = "IsJumping", Value = true }, { Crossfade = 0.05 })
    machine:AddTransition(sJump, sLand, { Bool = "IsJumping", Value = false }, { Crossfade = 0.06 })
    machine:AddTransition(sIdle, sCrouch, { Bool = "IsCrouching", Value = true }, { Crossfade = 0.05 })
    machine:AddTransition(sCrouch, sIdle, { Bool = "IsCrouching", Value = false }, { Crossfade = 0.10 })
    machine:AddTransition(sCrouch, sHit, { Bool = "DoHit", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sJump, sHit, { Bool = "DoHit", Value = true }, { Crossfade = 0.06 })

    -- Hit / Death / Victory
    machine:AddTransition(sIdle, sHit, { Bool = "DoHit", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sGuard, sHit, { Bool = "DoHit", Value = true }, { Crossfade = 0.06 })
    machine:AddTransition(sHit, sIdle, { Finished = true }, { Crossfade = 0.12 })

    machine:AddTransition(nil, sDeath, { Bool = "IsDead", Value = true }, { Priority = -2, Crossfade = 0.10 })
    machine:AddTransition(sDeath, sIdle, { Bool = "IsDead", Value = false }, { Crossfade = 0.10 })

    machine:AddTransition(sIdle, sVictory, { Bool = "IsVictory", Value = true }, { Crossfade = 0.15 })
    machine:AddTransition(sVictory, sIdle, { Bool = "IsVictory", Value = false }, { Crossfade = 0.15 })

    machine:SetInitialState(sIdle)
    graph:SetRoot(machine)
end

function BeginPlay()
    BuildAnimGraph()
end

function OnReload()
    BuildAnimGraph()
end
