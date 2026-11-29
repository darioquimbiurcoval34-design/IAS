--[[
    COKEHUB // BLOX FRUITS — DATA MODULE
    Quest ranges, boss positions, entrances, redeem codes, and UI themes.
]]

local Data = {}

local function V(x, y, z)
    return Vector3.new(x, y, z)
end

Data.QUEST_TABLE = {
    { s = 1, m = 9, n = 'Bandit', q = 'BanditQuest1', step = 1, npc = V(1060.9, 16.5, 1547.8), mob = V(1038.6, 41.3, 1576.5) },
    { s = 1, m = 14, n = 'Monkey', q = 'JungleQuest', step = 1, npc = V(-1601.7, 36.9, 153.4), mob = V(-1448.1, 50.9, 63.6) },
    { s = 1, m = 29, n = 'Gorilla', q = 'JungleQuest', step = 2, npc = V(-1601.7, 36.9, 153.4), mob = V(-1142.6, 40.5, -515.4) },
    { s = 1, m = 39, n = 'Pirate', q = 'BuggyQuest1', step = 1, npc = V(-1140.2, 4.8, 3827.4), mob = V(-1201.1, 40.6, 3857.6) },
    { s = 1, m = 59, n = 'Brute', q = 'BuggyQuest1', step = 2, npc = V(-1140.2, 4.8, 3827.4), mob = V(-1387.5, 24.6, 4101.0) },
    { s = 1, m = 74, n = 'Desert Bandit', q = 'DesertQuest', step = 1, npc = V(896.5, 6.4, 4390.1), mob = V(985.0, 16.1, 4417.9) },
    { s = 1, m = 89, n = 'Desert Officer', q = 'DesertQuest', step = 2, npc = V(896.5, 6.4, 4390.1), mob = V(1547.2, 14.5, 4381.8) },
    { s = 1, m = 99, n = 'Snow Bandit', q = 'SnowQuest', step = 1, npc = V(1386.8, 87.3, -1298.4), mob = V(1356.3, 105.8, -1328.2) },
    { s = 1, m = 119, n = 'Snowman', q = 'SnowQuest', step = 2, npc = V(1386.8, 87.3, -1298.4), mob = V(1218.8, 138.0, -1488.0) },
    { s = 1, m = 149, n = 'Chief Petty Officer', q = 'MarineQuest2', step = 1, npc = V(-5035.5, 28.7, 4324.2), mob = V(-4931.2, 65.8, 4121.8) },
    { s = 1, m = 174, n = 'Sky Bandit', q = 'SkyQuest', step = 1, npc = V(-4842.1, 717.7, -2623.0), mob = V(-4955.6, 365.5, -2908.2) },
    { s = 1, m = 189, n = 'Dark Master', q = 'SkyQuest', step = 2, npc = V(-4842.1, 717.7, -2623.0), mob = V(-5148.2, 439.0, -2333.0) },
    { s = 1, m = 209, n = 'Prisoner', q = 'PrisonerQuest', step = 1, npc = V(5310.6, 0.4, 474.9), mob = V(4937.3, 0.3, 649.6) },
    { s = 1, m = 249, n = 'Dangerous Prisoner', q = 'PrisonerQuest', step = 2, npc = V(5310.6, 0.4, 474.9), mob = V(5099.7, 0.4, 1055.8) },
    { s = 1, m = 274, n = 'Toga Warrior', q = 'ColosseumQuest', step = 1, npc = V(-1577.8, 7.4, -2984.5), mob = V(-1872.5, 49.1, -2913.8) },
    { s = 1, m = 299, n = 'Gladiator', q = 'ColosseumQuest', step = 2, npc = V(-1577.8, 7.4, -2984.5), mob = V(-1521.4, 81.2, -3066.3) },
    { s = 1, m = 324, n = 'Military Soldier', q = 'MagmaQuest', step = 1, npc = V(-5316.1, 12.3, 8517.0), mob = V(-5369.0, 61.2, 8556.5) },
    { s = 1, m = 374, n = 'Military Spy', q = 'MagmaQuest', step = 2, npc = V(-5316.1, 12.3, 8517.0), mob = V(-5787.0, 75.8, 8651.7) },
    { s = 1, m = 399, n = 'Fishman Warrior', q = 'FishmanQuest', step = 1, npc = V(61122.7, 18.5, 1569.4), mob = V(60844.1, 98.5, 1298.4) },
    { s = 1, m = 449, n = 'Fishman Commando', q = 'FishmanQuest', step = 2, npc = V(61122.7, 18.5, 1569.4), mob = V(61738.4, 64.2, 1433.8) },
    { s = 1, m = 474, n = "God's Guard", q = 'SkyExp1Quest', step = 1, npc = V(-4721.9, 845.3, -1953.8), mob = V(-4628.0, 866.9, -1931.2) },
    { s = 1, m = 524, n = 'Shanda', q = 'SkyExp1Quest', step = 2, npc = V(-7863.2, 5545.5, -378.4), mob = V(-7685.1, 5601.1, -441.4) },
    { s = 1, m = 549, n = 'Royal Squad', q = 'SkyExp2Quest', step = 1, npc = V(-7903.4, 5636.0, -1410.9), mob = V(-7654.3, 5637.1, -1407.8) },
    { s = 1, m = 624, n = 'Royal Soldier', q = 'SkyExp2Quest', step = 2, npc = V(-7903.4, 5636.0, -1410.9), mob = V(-7793.4, 5607.2, -2016.6) },
    { s = 1, m = 649, n = 'Galley Pirate', q = 'FountainQuest', step = 1, npc = V(5258.3, 38.5, 4050.0), mob = V(4819.9, 0.3, 3812.7) },
    { s = 1, m = 650, n = 'Galley Captain', q = 'FountainQuest', step = 2, npc = V(5258.3, 38.5, 4050.0), mob = V(5527.5, 5.4, 3948.6) },

    { s = 2, m = 724, n = 'Raider', q = 'Area1Quest', step = 1, npc = V(-427.6, 73.3, 1835.4), mob = V(-815.5, 140.2, 1616.8) },
    { s = 2, m = 749, n = 'Mercenary', q = 'Area1Quest', step = 2, npc = V(-427.6, 73.3, 1835.4), mob = V(-920.3, 281.0, 956.2) },
    { s = 2, m = 774, n = 'Swan Pirate', q = 'Area2Quest', step = 1, npc = V(636.8, 73.4, 918.0), mob = V(851.7, 121.9, 1247.0) },
    { s = 2, m = 799, n = 'Factory Staff', q = 'Area2Quest', step = 2, npc = V(636.8, 73.4, 918.0), mob = V(295.0, 73.0, -56.0) },
    { s = 2, m = 874, n = 'Marine Lieutenant', q = 'MarineQuest3', step = 1, npc = V(-2442.0, 73.4, -3217.5), mob = V(-2086.4, 75.0, -3179.0) },
    { s = 2, m = 899, n = 'Marine Captain', q = 'MarineQuest3', step = 2, npc = V(-2442.0, 73.4, -3217.5), mob = V(-2010.5, 73.0, -3326.6) },
    { s = 2, m = 949, n = 'Zombie', q = 'GraveyardQuest', step = 1, npc = V(-5396.7, 48.9, -755.8), mob = V(-5407.4, 50.4, -1127.3) },
    { s = 2, m = 974, n = 'Vampire', q = 'GraveyardQuest', step = 2, npc = V(-5396.7, 48.9, -755.8), mob = V(-6033.0, 7.0, -1317.0) },
    { s = 2, m = 1049, n = 'Snow Trooper', q = 'SnowMountainQuest', step = 1, npc = V(460.2, 403.8, -5475.7), mob = V(327.0, 403.8, -5400.0) },
    { s = 2, m = 1099, n = 'Winter Warrior', q = 'SnowMountainQuest', step = 2, npc = V(460.2, 403.8, -5475.7), mob = V(523.8, 403.8, -5618.9) },
    { s = 2, m = 1124, n = 'Lab Subordinate', q = 'IceSideQuest', step = 1, npc = V(-5429.0, 16.0, -5298.0), mob = V(-5621.4, 20.8, -5141.5) },
    { s = 2, m = 1174, n = 'Horned Warrior', q = 'IceSideQuest', step = 2, npc = V(-5429.0, 16.0, -5298.0), mob = V(-5819.4, 62.4, -5561.4) },
    { s = 2, m = 1199, n = 'Magma Ninja', q = 'HotIslandQuest', step = 1, npc = V(-5478.4, 16.0, -5246.9), mob = V(-5428.0, 78.0, -5959.0) },
    { s = 2, m = 1249, n = 'Lava Pirate', q = 'HotIslandQuest', step = 2, npc = V(-5478.4, 16.0, -5246.9), mob = V(-5760.8, 72.2, -5764.4) },
    { s = 2, m = 1274, n = 'Ship Deckhand', q = 'ShipQuest', step = 1, npc = V(906.5, 125.0, 33078.7), mob = V(809.3, 181.5, 33328.3) },
    { s = 2, m = 1299, n = 'Ship Engineer', q = 'ShipQuest', step = 2, npc = V(906.5, 125.0, 33078.7), mob = V(989.0, 181.5, 33422.0) },
    { s = 2, m = 1324, n = 'Ship Steward', q = 'ShipQuest', step = 3, npc = V(906.5, 125.0, 33078.7), mob = V(884.7, 256.5, 33451.9) },
    { s = 2, m = 1349, n = 'Ship Officer', q = 'ShipQuest', step = 4, npc = V(906.5, 125.0, 33078.7), mob = V(822.1, 310.5, 33341.7) },
    { s = 2, m = 1374, n = 'Arctic Warrior', q = 'FrostQuest', step = 1, npc = V(5668.9, 28.5, -6483.4), mob = V(5800.0, 28.5, -6500.0) },
    { s = 2, m = 1424, n = 'Snow Lurker', q = 'FrostQuest', step = 2, npc = V(5668.9, 28.5, -6483.4), mob = V(5900.0, 28.5, -6700.0) },
    { s = 2, m = 1449, n = 'Sea Soldier', q = 'ForgottenQuest', step = 1, npc = V(-3054.0, 237.2, -10145.0), mob = V(-3190.0, 237.0, -10400.0) },
    { s = 2, m = 1450, n = 'Water Fighter', q = 'ForgottenQuest', step = 2, npc = V(-3054.0, 237.2, -10145.0), mob = V(-3385.0, 239.0, -10542.0) },

    { s = 3, m = 1524, n = 'Pirate Millionaire', q = 'PiratePortQuest', step = 1, npc = V(-289.8, 43.8, 5579.9), mob = V(-471.0, 74.0, 5904.0) },
    { s = 3, m = 1549, n = 'Pistol Billionaire', q = 'PiratePortQuest', step = 2, npc = V(-289.8, 43.8, 5579.9), mob = V(-469.0, 74.0, 5904.0) },
    { s = 3, m = 1574, n = 'Dragon Crew Warrior', q = 'VenomCrewQuest', step = 1, npc = V(5214.3, 1003.5, 759.5), mob = V(6461.0, 383.0, 60.0) },
    { s = 3, m = 1624, n = 'Dragon Crew Archer', q = 'VenomCrewQuest', step = 2, npc = V(5214.3, 1003.5, 759.5), mob = V(6594.0, 383.0, 139.0) },
    { s = 3, m = 1649, n = 'Hydra Enforcer', q = 'VenomCrewQuest', step = 3, npc = V(5214.3, 1003.5, 759.5), mob = V(5710.0, 1022.0, 428.0) },
    { s = 3, m = 1699, n = 'Venomous Assailant', q = 'VenomCrewQuest', step = 4, npc = V(5214.3, 1003.5, 759.5), mob = V(5545.0, 1022.0, 282.0) },
    { s = 3, m = 1724, n = 'Marine Commodore', q = 'MarineTreeIsland', step = 1, npc = V(2179.3, 28.7, -6740.0), mob = V(2298.0, 432.5, -7144.5) },
    { s = 3, m = 1774, n = 'Marine Rear Admiral', q = 'MarineTreeIsland', step = 2, npc = V(2179.3, 28.7, -6740.0), mob = V(2764.2, 432.5, -7144.5) },
    { s = 3, m = 1799, n = 'Fishman Raider', q = 'TurtleQuestA', step = 1, npc = V(-10812.4, 332.4, -8665.4), mob = V(-10993.0, 332.0, -8940.0) },
    { s = 3, m = 1824, n = 'Fishman Captain', q = 'TurtleQuestA', step = 2, npc = V(-10812.4, 332.4, -8665.4), mob = V(-10856.0, 332.0, -9300.0) },
    { s = 3, m = 1849, n = 'Forest Pirate', q = 'DeepForestIsland', step = 1, npc = V(-13232.7, 332.4, -7626.0), mob = V(-11975.8, 331.8, -10620.0) },
    { s = 3, m = 1899, n = 'Mythological Pirate', q = 'DeepForestIsland', step = 2, npc = V(-13232.7, 332.4, -7626.0), mob = V(-13545.0, 470.0, -6917.0) },
    { s = 3, m = 1924, n = 'Jungle Pirate', q = 'DeepForestIsland2', step = 1, npc = V(-12682.1, 390.9, -9902.1), mob = V(-12107.0, 332.0, -10549.0) },
    { s = 3, m = 1974, n = 'Musketeer Pirate', q = 'DeepForestIsland2', step = 2, npc = V(-12682.1, 390.9, -9902.1), mob = V(-11832.0, 332.0, -10440.0) },
    { s = 3, m = 1999, n = 'Reborn Skeleton', q = 'GraveyardIslandQuest', step = 1, npc = V(-9451.4, 142.2, 5553.6), mob = V(-9508.6, 142.1, 5737.4) },
    { s = 3, m = 2024, n = 'Living Zombie', q = 'GraveyardIslandQuest', step = 2, npc = V(-9451.4, 142.2, 5553.6), mob = V(-9308.0, 142.1, 5870.0) },
    { s = 3, m = 2049, n = 'Demonic Soul', q = 'GraveyardIslandQuest', step = 3, npc = V(-9451.4, 142.2, 5553.6), mob = V(-9507.0, 172.0, 6158.0) },
    { s = 3, m = 2074, n = 'Posessed Mummy', q = 'GraveyardIslandQuest', step = 4, npc = V(-9451.4, 142.2, 5553.6), mob = V(-9320.0, 142.1, 6300.0) },
    { s = 3, m = 2099, n = 'Peanut Scout', q = 'NutsIslandQuest', step = 1, npc = V(-2105.5, 37.2, -10195.5), mob = V(-2000.0, 122.5, -10200.0) },
    { s = 3, m = 2124, n = 'Peanut President', q = 'NutsIslandQuest', step = 2, npc = V(-2105.5, 37.2, -10195.5), mob = V(-2150.6, 122.5, -10359.0) },
    { s = 3, m = 2149, n = 'Ice Cream Chef', q = 'IceCreamIslandQuest', step = 1, npc = V(-819.4, 64.9, -10967.3), mob = V(-789.9, 209.4, -11009.9) },
    { s = 3, m = 2199, n = 'Ice Cream Commander', q = 'IceCreamIslandQuest', step = 2, npc = V(-819.4, 64.9, -10967.3), mob = V(-789.9, 209.4, -11009.9) },
    { s = 3, m = 2224, n = 'Cookie Crafter', q = 'CakeQuest1', step = 1, npc = V(-2022.3, 36.9, -12031.0), mob = V(-2321.7, 36.7, -12216.8) },
    { s = 3, m = 2249, n = 'Cake Guard', q = 'CakeQuest1', step = 2, npc = V(-2022.3, 36.9, -12031.0), mob = V(-1418.1, 36.7, -12255.7) },
    { s = 3, m = 2274, n = 'Baking Staff', q = 'CakeQuest2', step = 1, npc = V(-1928.3, 37.7, -12840.6), mob = V(-1980.4, 36.7, -12983.8) },
    { s = 3, m = 2299, n = 'Head Baker', q = 'CakeQuest2', step = 2, npc = V(-1928.3, 37.7, -12840.6), mob = V(-2251.6, 52.3, -13033.4) },
    { s = 3, m = 2324, n = 'Cocoa Warrior', q = 'ChocQuest1', step = 1, npc = V(231.8, 23.9, -12200.3), mob = V(168.0, 26.2, -12238.9) },
    { s = 3, m = 2349, n = 'Chocolate Bar Battler', q = 'ChocQuest1', step = 2, npc = V(231.8, 23.9, -12200.3), mob = V(701.3, 25.6, -12708.2) },
    { s = 3, m = 2374, n = 'Sweet Thief', q = 'ChocQuest2', step = 1, npc = V(151.2, 23.9, -12774.6), mob = V(-140.3, 25.6, -12652.3) },
    { s = 3, m = 2399, n = 'Candy Rebel', q = 'ChocQuest2', step = 2, npc = V(151.2, 23.9, -12774.6), mob = V(47.9, 25.6, -13029.2) },
    { s = 3, m = 2424, n = 'Candy Pirate', q = 'CandyQuest1', step = 1, npc = V(-1149.3, 13.6, -14445.6), mob = V(-1437.6, 17.1, -14385.7) },
    { s = 3, m = 2449, n = 'Snow Demon', q = 'CandyQuest1', step = 2, npc = V(-1149.3, 13.6, -14445.6), mob = V(-916.2, 17.1, -14638.8) },
    { s = 3, m = 2474, n = 'Isle Outlaw', q = 'TikiQuest1', step = 1, npc = V(-16548.8, 55.6, -172.8), mob = V(-16122.4, 10.6, -257.4) },
    { s = 3, m = 2499, n = 'Island Boy', q = 'TikiQuest1', step = 2, npc = V(-16548.8, 55.6, -172.8), mob = V(-16736.2, 20.5, -131.7) },
    { s = 3, m = 2524, n = 'Sun-kissed Warrior', q = 'TikiQuest2', step = 1, npc = V(-16541.0, 54.8, 1051.5), mob = V(-16413.5, 54.6, 1054.4) },
    { s = 3, m = 2549, n = 'Isle Champion', q = 'TikiQuest2', step = 2, npc = V(-16541.0, 54.8, 1051.5), mob = V(-16787.3, 20.6, 992.1) },
    { s = 3, m = 2574, n = 'Serpent Hunter', q = 'TikiQuest3', step = 1, npc = V(-16665.2, 104.6, 1579.7), mob = V(-16654.8, 105.3, 1579.7) },
    { s = 3, m = 99999, n = 'Skull Slayer', q = 'TikiQuest3', step = 2, npc = V(-16665.2, 104.6, 1579.7), mob = V(-16654.8, 105.3, 1579.7) },
}


Data.BOSS_TABLE = {
    { name = 'Jeremy Hector', pos = V(1221.4, 15.2, 1567.3) },
    { name = 'Buggy', pos = V(-1144.9, 21.8, 4229.1) },
    { name = 'Choo Choo', pos = V(-1751.1, 34.7, -3109.8) },
    { name = 'Skeleton Commander', pos = V(3855.8, 20.1, -1172.4) },
    { name = 'Suzaku', pos = V(1372.9, 86.9, -1271.8) },
    { name = 'rip_indra True Form', pos = V(-1499.8, 16.4, -399.6) },
    { name = 'Dough King', pos = V(2233.2, 45.1, -5978.4) },
    { name = 'Cake Prince', pos = V(-2060.4, 138.6, -12180.0) },
    { name = 'Kitsune Queen', pos = V(-1099.4, 332.6, -883.4) },
    { name = 'Terror Machete', pos = V(-1401.5, 20.5, -1090.9) },
    { name = 'Leviathan', pos = V(-9500.0, 140.0, 5700.0) },
    { name = 'Beautiful Pirate', pos = V(5286.4, 159.4, -104.9) },
    { name = 'Long Ma', pos = V(-2600.0, 345.0, -1200.0) },
    { name = 'Demon Remnant', pos = V(-1250.0, 18.0, 3200.0) },
}


Data.ENTRANCES = {
    V(61163.85, 11.68, 1819.78),
    V(-4607.82, 872.54, -1667.56),
    V(-7894.62, 5547.14, -380.29),
    V(-283.57, 25.28, 5262.32),
    V(-496.5, 16.4, -318.7),
    V(1200.0, 20.0, 2600.0),
}


Data.Themes = {
    Anime = {
        Background = Color3.fromRGB(18, 10, 34),
        Panel = Color3.fromRGB(38, 22, 66),
        PanelHi = Color3.fromRGB(72, 38, 112),
        Accent = Color3.fromRGB(255, 120, 200),
        AccentAlt = Color3.fromRGB(90, 230, 255),
        Text = Color3.fromRGB(255, 244, 252),
        Dim = Color3.fromRGB(205, 176, 230),
    },
    Dark = {
        Background = Color3.fromRGB(8, 8, 14),
        Panel = Color3.fromRGB(18, 18, 28),
        PanelHi = Color3.fromRGB(30, 30, 44),
        Accent = Color3.fromRGB(0, 210, 255),
        AccentAlt = Color3.fromRGB(150, 120, 255),
        Text = Color3.fromRGB(235, 235, 245),
        Dim = Color3.fromRGB(145, 145, 165),
    },
    Sakura = {
        Background = Color3.fromRGB(20, 8, 22),
        Panel = Color3.fromRGB(42, 16, 44),
        PanelHi = Color3.fromRGB(64, 26, 66),
        Accent = Color3.fromRGB(255, 105, 180),
        AccentAlt = Color3.fromRGB(255, 210, 120),
        Text = Color3.fromRGB(255, 235, 245),
        Dim = Color3.fromRGB(200, 160, 190),
    },
    Emerald = {
        Background = Color3.fromRGB(6, 16, 12),
        Panel = Color3.fromRGB(14, 34, 26),
        PanelHi = Color3.fromRGB(22, 52, 40),
        Accent = Color3.fromRGB(70, 255, 170),
        AccentAlt = Color3.fromRGB(90, 210, 255),
        Text = Color3.fromRGB(225, 255, 240),
        Dim = Color3.fromRGB(150, 190, 170),
    },
}


Data.REDEEM_CODES = {
    'Sub2CaptainMaui', 'Sub2OfficialNoobie', 'JOYBOY', 'BIGNEWS', 'THEGREATESTGAME',
    'BLUXXY', 'ADMIN_SECRETV2', 'StatsRefund', 'Axiore', 'Fudd10',
    'TantaiGaming', 'Sub2Daigrock', 'Sub2Fer999', 'kittgaming', 'chandler',
    'noobmaster123', 'subtorobinhoodgamer', 'NOTDS', 'tripleawesome123',
    'DEVSCOOKING', 'LUCKYDAY', 'PRIDE2023', 'SIXHOURS', 'THIRTEAM',
    'Update20', 'Enyu_is_Pro', 'Magicbus', 'Starcodeheo', 'JCWK',
    'KittGaming', 'Bluxxy', 'TheGreatAce', 'StrawHatMaine',
    'SUB2GAMERROBOT_EXP1', 'Sub2UncleKizaru', 'SUB2GAMERROBOT_RESET1',
}


return Data
