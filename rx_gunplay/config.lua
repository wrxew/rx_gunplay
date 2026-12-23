Config = Config or {}

Config.FireModes = {
    Enabled = true,
    Command = 'firemode',
    DefaultKey = 'J',
    ApplyToAllFirearms = true,
    Weapons = {
        -- 'WEAPON_M4TRAIN'
    },
    Modes = {
        { Name = 'AUTO', Label = 'AUTO' },
        { Name = 'SEMI', Label = 'SEMI' },
        { Name = 'SAFE', Label = 'SAFE' }
    },
    Messages = {
        Changed = 'Modo de disparo: ~b~%s',
        NoWeapon = '~y~Equipa un arma de fuego para cambiar el modo.',
        Unsupported = '~y~Esta arma no tiene selector de disparo.'
    },
    Subtitle = {
        X = 0.975,
        Y = 0.48,
        Scale = 0.38,
        DurationMs = 1800
    }
}

Config.Recoil = {
    Enabled = true,
    ApplyOnlyToFireModeWeapons = true,
    TickMs = 0,
    BurstResetMs = 280,
    RecoveryDelayMs = 60,
    SemiRecoilMultiplier = 0.72,
    SemiRecoveryMultiplier = 1.25,
    AutoBurstGrowth = 0.085,
    MaxBurstMultiplier = 1.9,
    AlternatingYaw = true,
    CameraShake = 0.028,

    DriveBy = {
        Enabled = true,
        PitchDirection = -1.0,
        VerticalMultiplier = 0.75,
        HorizontalMultiplier = 0.90,
        KickVelocityMultiplier = 0.80,
        ReturnSpeedMultiplier = 1.20,
        MaxPitchDebt = 2.75,
        MaxYawDebt = 2.00,
        CameraShakeMultiplier = 0.65
    },

    Multipliers = {
        Aiming = 0.7,
        HipFire = 1.15,
        FirstPerson = 0.9,
        Crouched = 0.8,
        Moving = 1.1,
        InVehicle = 1.18
    },

    Default = {
        VerticalImpulse = 0.4,
        HorizontalImpulse = 0.15,
        HorizontalBias = 0.0,
        KickVelocity = 17.5,
        ReturnSpeed = 10.5,
        VelocityDamping = 13.0,
        MaxPitchDebt = 6.5,
        MaxYawDebt = 2.8,
        FirstShotMultiplier = 1.0
    },

    Groups = {
        Pistol = {
            Weapons = {
                'WEAPON_PISTOL',
                'WEAPON_COMBATPISTOL',
                'WEAPON_PISTOL_MK2',
                'WEAPON_HEAVYPISTOL',
                'WEAPON_APPISTOL',
                'WEAPON_PISTOL50'
            },
            VerticalImpulse = 0.36,
            HorizontalImpulse = 0.13,
            KickVelocity = 16.5,
            ReturnSpeed = 12.5,
            MaxPitchDebt = 4.8,
            MaxYawDebt = 2.1
        },
        SMG = {
            Weapons = {
                'WEAPON_SMG',
                'WEAPON_SMG_MK2',
                'WEAPON_MICROSMG',
                'WEAPON_MINISMG',
                'WEAPON_COMBATPDW'
            },
            VerticalImpulse = 0.29,
            HorizontalImpulse = 0.16,
            KickVelocity = 15.5,
            ReturnSpeed = 11.5,
            MaxPitchDebt = 5.4,
            MaxYawDebt = 2.6
        },
        Rifle = {
            Weapons = {
                'WEAPON_CARBINERIFLE',
                'WEAPON_CARBINERIFLE_MK2',
                'WEAPON_ASSAULTRIFLE',
                'WEAPON_ASSAULTRIFLE_MK2',
                'WEAPON_SPECIALCARBINE',
                'WEAPON_SPECIALCARBINE_MK2',
                'WEAPON_BULLPUPRIFLE',
                'WEAPON_MILITARYRIFLE',
                'WEAPON_TACTICALRIFLE',
                'WEAPON_M4TRAIN',
                'WEAPON_MK18',
                'WEAPON_KS1',
                'WEAPON_NOVESKEN4',
                'WEAPON_M4FSP',
                'WEAPON_CSAW'
            },
            VerticalImpulse = 0.44,
            HorizontalImpulse = 0.18,
            KickVelocity = 18.5,
            ReturnSpeed = 9.8,
            MaxPitchDebt = 7.2,
            MaxYawDebt = 3.2
        },
        MachineGun = {
            Weapons = {
                'WEAPON_MG',
                'WEAPON_COMBATMG',
                'WEAPON_COMBATMG_MK2',
                'WEAPON_GUSENBERG'
            },
            VerticalImpulse = 0.4,
            HorizontalImpulse = 0.19,
            KickVelocity = 18.0,
            ReturnSpeed = 9.4,
            MaxPitchDebt = 7.4,
            MaxYawDebt = 3.4
        },
        Shotgun = {
            Weapons = {
                'WEAPON_PUMPSHOTGUN',
                'WEAPON_PUMPSHOTGUN_MK2',
                'WEAPON_SAWNOFFSHOTGUN',
                'WEAPON_BULLPUPSHOTGUN',
                'WEAPON_HEAVYSHOTGUN'
            },
            VerticalImpulse = 0.25,
            HorizontalImpulse = 0.13,
            KickVelocity = 8.0,
            ReturnSpeed = 8.0,
            VelocityDamping = 11.0,
            MaxPitchDebt = 9.2,
            MaxYawDebt = 3.2
        },
        Sniper = {
            Weapons = {
                'WEAPON_SNIPERRIFLE',
                'WEAPON_HEAVYSNIPER',
                'WEAPON_MARKSMANRIFLE',
                'WEAPON_MARKSMANRIFLE_MK2'
            },
            VerticalImpulse = 0.76,
            HorizontalImpulse = 0.14,
            KickVelocity = 21.0,
            ReturnSpeed = 7.5,
            MaxPitchDebt = 6.4,
            MaxYawDebt = 2.1
        }
    },

    Weapons = {
        WEAPON_M4TRAIN = {
            VerticalImpulse = 0.41,
            HorizontalImpulse = 0.16,
            KickVelocity = 18.0,
            ReturnSpeed = 10.2,
            MaxPitchDebt = 6.7,
            MaxYawDebt = 2.9
        }
    }
}

Config.Movement = {
    Enabled = true,

    Messages = {
        Spam = '~y~No puedes cambiar de postura tan rapido.',
        Blocked = '~y~No puedes usar esa postura ahora.',
        HeavyWeight = '~o~Estas cargando demasiado peso. Tu movimiento se ha reducido.',
        LegSevere = '~r~Herida grave en pierna. No puedes correr correctamente.'
    },

    Crouch = {
        Enabled = true,
        Command = 'crouch',
        DefaultKey = 'LCONTROL',
        MoveRate = 0.55,
        RecoilMultiplier = 0.85,
        DisableSprint = true,
        DisableJump = true,
        TransitionMs = 450,
        AntiSpamMs = 900,
        Clipset = 'move_ped_crouched',
        StrafeClipset = 'move_ped_crouched_strafing',
        BlockInVehicle = true,
        BlockWhileSwimming = true,
        BlockWhileFalling = true
    },

    Prone = {
        Enabled = true,
        Command = 'prone',
        DefaultKey = 'Z',
        MoveRate = 0.28,
        RecoilMultiplier = 0.65,
        DisableSprint = true,
        DisableJump = true,
        DisableMelee = true,
        DisableRoll = true,
        EnterMs = 900,
        ExitMs = 1000,
        AntiSpamMs = 1500,
        AllowFire = true,
        BlockInVehicle = true,
        BlockWhileSwimming = true,
        BlockWhileFalling = true,
        IdleDict = 'missfbi3_sniping',
        IdleAnim = 'prone_dave',
        CrawlDict = 'move_crawl',
        ForwardAnim = 'onfront_fwd',
        BackwardAnim = 'onfront_bwd'
    },

    WoundMovement = {
        Enabled = true,

        Legs = {
            LightSeverity = 25.0,
            MediumSeverity = 55.0,
            SevereSeverity = 80.0,

            LightMoveRate = 0.90,
            MediumMoveRate = 0.72,
            SevereMoveRate = 0.55,

            DisableSprintAt = 55.0,
            DisableJumpAt = 45.0,
            ForceInjuredClipsetAt = 35.0,
            FallChanceAtSevere = 0.12,
            FallCooldownMs = 1800,
            Clipset = 'move_m@injured'
        },

        Chest = {
            ReduceStamina = true,
            MoveRateAtSevere = 0.82,
            SprintMultiplierAtSevere = 0.70
        }
    },

    Weight = {
        Enabled = true,
        UseOxInventory = true,
        UpdateMs = 2000,
        DefaultMaxWeight = 30000,
        NotifyAtPercent = 85,
        NotifyCooldownMs = 15000,

        Levels = {
            { Percent = 50, MoveRate = 1.00, SprintMultiplier = 1.00, DisableJump = false },
            { Percent = 70, MoveRate = 0.94, SprintMultiplier = 0.90, DisableJump = false },
            { Percent = 85, MoveRate = 0.86, SprintMultiplier = 0.75, DisableJump = false },
            { Percent = 95, MoveRate = 0.76, SprintMultiplier = 0.55, DisableJump = true },
            { Percent = 100, MoveRate = 0.65, SprintMultiplier = 0.35, DisableJump = true }
        }
    },

    Lean = {
        Enabled = true,
        LeftCommand = 'leanleft',
        RightCommand = 'leanright',
        DefaultLeftKey = 'Q',
        DefaultRightKey = 'E',

        OnlyWithWeapon = false,
        DisableSprint = true,
        DisableJump = true,
        RecoilMultiplier = 0.92,
        MaxLeanAngle = 12.0,
        TransitionMs = 250,

        BlockInVehicle = true,
        BlockWhileProne = true,
        BlockWhileSwimming = true,
        BlockWhileFalling = true
    }
}

Config.Stress = {
    Enabled = true,
    MaxStress = 100.0,
    RecoveryDelayMs = 7000,
    RecoveryPerSecond = 8.0,
    EquippedWeaponRecoveryMultiplier = 0.30,
    EffectThreshold = 35.0,
    ShotFailureMaxChance = 0.14,
    ShotFailureDurationMs = 140,
    ShotFailureRollMs = 120,
    ReloadFailureMaxChance = 75.0,
    ReloadBlockMs = 900,
    ShotsPerStressIncrease = 10,
    StressIncreasePerBatch = 3.00,
    ModeMultipliers = {
        AUTO = 1.0,
        SEMI = 0.75
    },

    SevereInjury = {
        Enabled = true,
        HealthThresholdPercent = 40.0,
        MinimumStressPercent = 50.0,
        MaximumStressPercent = 100.0
    },

    VisualEffects = {
        Enabled = true,
        Texture = 'assets/stress_vignette.png',
        Threshold = 20.0,
        CriticalThreshold = 70.0,
        MaxAlpha = 210,
        PulseAlpha = 18,
        PulseSpeed = 1.6,
    },

    Subtitle = {
        X = 0.975,
        Y = 0.750,
        Scale = 0.35,
        MinVisibleStress = 0.1,
        EventDurationMs = 1200
    }
}

Config.Wounds = {
    Enabled = true,
    DisableVanillaHealthRegeneration = true,
    MinimumAliveHealth = 100,
    DuplicateHitWindowMs = 35,

    BoneZones = {
        Legs = {
            58271, 63931, 14201, 2108, 46078,
            51826, 36864, 52301, 20781, 16335
        },
        Arms = {
            45509, 61163, 18905, 26610, 4089, 4090,
            40269, 28252, 57005, 58866, 64016, 64017
        },
        Chest = {
            24816, 24817, 24818, 10706, 57597, 64729, 11816
        }
    },

    SeverityPerHit = {
        Legs = 35.0,
        Arms = 32.0,
        Chest = 45.0
    },

    Legs = {
        Clipset = 'move_m@injured',
        MinMoveRate = 0.68,
        MaxMoveRate = 0.94
    },

    Chest = {
        ExtraDamage = 18
    },

    Arms = {
        MaxRecoilIncrease = 0.55,
        MaxSpreadIncrease = 1.10
    },

    Bandage = {
        Item = 'bandage',
        DurationMs = 30000,
        MaxStackedDurationMs = 60000,
        TickMs = 1000,
        HealthPerTick = 1,
        SeverityRecoveryPerTick = 3.0,
        BleedDamageMultiplier = 0.25
    },

    Bleeding = {
        HealthThresholdPercent = 35.0,
        Damage = 2,
        TickMs = 4500,
        TrailIntervalMs = 2500,
        TrailMinDistance = 0.65,
        TrailLifetimeMs = 180000,
        ServerMinTrailIntervalMs = 1200,
        MaxServerDistance = 5.0,
        MaxActiveTrails = 120,
        StreamDistance = 180.0,
        DecalType = 1010,
        Width = 0.34,
        Height = 0.34
    },

    Subtitle = {
        X = 0.975,
        Y = 0.695,
        Scale = 0.35,
        EventDurationMs = 2200
    }
}

Config.Hability = {
    Enabled = true,
    Command = 'gunhab',
    AdminResetCommand = 'resgunhab',
    AdminMaxCommand = 'habmax',
    File = 'data/hability.json',
    BackupFile = 'data/hability.backup.json',
    StorageSchemaVersion = 2,
    MaxSkill = 100.0,
    ProgressIntervalMs = 60000,
    ClientSyncTickMs = 5000,
    SyncRequestTimeoutMs = 10000,
    ClientShotBatch = 12,
    ClientShotFlushMs = 8000,

    Menu = {
        Title = 'Habilidades de armas',
        Align = 'center-right'
    },

    TimeProgressPerMinute = {
        Recoil = 0.020,
        Reload = 0.018,
        Handling = 0.020,
        Stress = 0.015
    },

    ActionLimitsPerMinute = {
        shot = 300,
        reload = 20,
        damage = 20,
        kill = 5
    },

    ActionGains = {
        shot = {
            Recoil = 0.0005,
            Handling = 0.00025
        },
        reload = {
            Reload = 0.005,
            Handling = 0.001
        },
        damage = {
            Stress = 0.005,
            Handling = 0.001
        },
        kill = {
            Stress = 0.010,
            Handling = 0.002
        }
    },

    Recoil = {
        Enabled = true,
        MaxReduction = 0.35
    },

    Reload = {
        Enabled = true,
        MaxSpeedBonus = 0.25,
        BaseDurationMs = {
            Pistol = 1900,
            SMG = 2200,
            Rifle = 2400,
            MachineGun = 2600,
            Shotgun = 2800,
            Sniper = 3000,
            Default = 2400
        }
    },

    Handling = {
        Enabled = true,
        MaxInstabilityReduction = 0.25
    },

    StressControl = {
        Enabled = true,
        MaxGainReduction = 0.45
    },

    CombatStress = {
        KillAmount = 40.0,
        DamageBaseAmount = 10.0,
        DamagePerHealthPoint = 0.75,
        DamageEventCooldownMs = 200
    }
}
