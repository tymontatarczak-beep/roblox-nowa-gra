--!strict
-- Central configuration for the New Player Interactive Tutorial.
-- Toggle `FORCE_TUTORIAL_IN_STUDIO` to test the full tutorial on every Studio Play session
-- (automatically ignored on live servers!).

local TutorialConfig = {}

-- ============================================================================
-- STUDIO TEST OVERRIDE (ONLY works inside Roblox Studio, never on live servers)
-- ============================================================================
TutorialConfig.FORCE_TUTORIAL_IN_STUDIO = false

-- ============================================================================
-- PERSISTENCE & STEP CONSTANTS
-- ============================================================================
TutorialConfig.DATASTORE_NAME = "PlayerTutorial_ReleaseTest1"

TutorialConfig.STEP_NONE = 0
TutorialConfig.STEP_TRAIN = 1
TutorialConfig.STEP_METEOR = 2
TutorialConfig.STEP_HATCH = 3

-- Step 1: Training
TutorialConfig.BOOST_PROMPT_STRENGTH = 5
TutorialConfig.TARGET_STRENGTH = 10

-- Step 2: Personal Tutorial Meteor (client-rendered, server-validated)
TutorialConfig.METEOR_ZONE = 1
TutorialConfig.METEOR_ID = 1 -- Meadow Common starter meteor
TutorialConfig.METEOR_SIZE_LEVEL = 1200 -- Nice visible starter Orb
TutorialConfig.METEOR_MAX_HITS = 5 -- Fixed 5 pickaxe hits (each hit removes exactly 1)
TutorialConfig.METEOR_HIT_INTERVAL = 0.55 -- Crisp pickaxe swing cadence
TutorialConfig.METEOR_FALLBACK_POS = Vector3.new(0, 0, -104) -- Open Meadow entrance center fallback

-- Step 3: Snappy incubation time for the tutorial Orb so the player doesn't wait 45s
TutorialConfig.TUTORIAL_ORB_INCUBATION_SECONDS = 5

return TutorialConfig
