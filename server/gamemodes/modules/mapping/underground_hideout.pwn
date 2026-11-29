/*==============================================================================
    Kajur Roleplay - Mapping: Private Underground Money Laundry Hideout
    Location: Red County / Fern Ridge Hills (858.50, -25.80, 63.35)
    Base Export: JOKS (Cutsie_Wootsie)
    Renovated by hotwill:
      - Replaced all see-through cage walls (mp_carter_cage) with 100% SOLID
        opaque dark charcoal bunker steel/concrete (ws_metalpanel1) for total privacy!
      - Cleared entire 12-meter North Back Wall & Center Floor so there is
        generous open space to line up 6-8 Washing Machines comfortably!
      - Kept sleek Guard Entry desk, Waiting Sofa (chill while waiting 2-3 min),
        tucked Far-East counting desk, bright overhead lamps, and exterior forest camo!
==============================================================================*/

#if defined _KAJUR_MAP_UNDERGROUND_INC
    #endinput
#endif
#define _KAJUR_MAP_UNDERGROUND_INC

#include <YSI/y_hooks>

hook OnPlayerConnect(playerid)
{
    // Remove Buildings (Underground Hideout Mapping)
    RemoveBuildingForPlayer(playerid, 13360, 870.539, -24.601, 64.117, 0.250);
    RemoveBuildingForPlayer(playerid, 12957, 861.523, -25.382, 62.851, 0.250);
    RemoveBuildingForPlayer(playerid, 759, 857.718, -9.882, 62.359, 0.250);
    RemoveBuildingForPlayer(playerid, 759, 853.539, -21.273, 62.406, 0.250);
    RemoveBuildingForPlayer(playerid, 12937, 873.992, -22.757, 65.101, 0.250);
    return 1;
}

hook OnGameModeInitEx()
{
    new tmpobjid;

    // ===================== SOLID OPAQUE PRIVATE BUNKER WALLS =====================
    // Front Doorway & South-West Wall
    tmpobjid = CreateDynamicObject(19389, 860.575683, -22.326232, 63.938545, 0.000000, 0.000000, 70.700012, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19368, 857.551818, -21.267549, 63.945293, 0.000000, 0.000000, 70.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // Reinforced Private Front Door
    tmpobjid = CreateDynamicObject(1499, 859.823730, -22.150074, 62.187744, 0.000000, 0.000000, -19.400016, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 18646, "matcolours", "grey-90-percent", 0xFF1E232A);
    SetDynamicObjectMaterial(tmpobjid, 1, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // Inner Hallway Privacy Walls (separating front corridor from back laundry bay)
    tmpobjid = CreateDynamicObject(19368, 862.550781, -21.225208, 63.945293, 0.000000, 0.000000, 160.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19368, 863.614013, -18.206888, 63.945293, 0.000000, 0.000000, 160.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19368, 864.680358, -15.179142, 63.945293, 0.000000, 0.000000, 160.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // East End Walls
    tmpobjid = CreateDynamicObject(19368, 878.278259, -15.642258, 63.945293, 0.000000, 0.000000, 160.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19368, 877.215087, -18.660572, 63.945293, 0.000000, 0.000000, 160.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // West Perimeter Walls
    tmpobjid = CreateDynamicObject(19458, 857.519775, -16.252279, 63.941066, 0.000000, 0.000000, -19.400007, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19458, 858.943542, -12.269092, 63.941066, 0.000000, 0.000000, -19.400007, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // North Back Wall (12m WIDE OPEN INSIDE — ideal for lining up 6-8 Washing Machines!)
    tmpobjid = CreateDynamicObject(19458, 874.148132, -12.597970, 63.941066, 0.000000, 0.000000, 70.599990, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19458, 865.073791, -9.402565, 63.941066, 0.000000, 0.000000, 70.599990, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // South-East Wall (behind Waiting Sofa)
    tmpobjid = CreateDynamicObject(19368, 866.638549, -14.734575, 63.945293, 0.000000, 0.000000, 250.599975, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);
    tmpobjid = CreateDynamicObject(19368, 869.649841, -15.869979, 63.945293, 0.000000, 0.000000, -111.299995, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "ws_metalpanel1", 0xFF2D333B);

    // Solid Dark Bunker Interior Ceiling (replaces see-through cage roof!)
    tmpobjid = CreateDynamicObject(19458, 859.309204, -16.680925, 65.611045, 0.000000, 90.000000, -19.400007, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "a51_floorpanel1", 0xFF242930);
    tmpobjid = CreateDynamicObject(19458, 861.893432, -17.591058, 65.601028, 0.000000, 90.000000, -19.400007, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "a51_floorpanel1", 0xFF242930);
    tmpobjid = CreateDynamicObject(19458, 864.403442, -11.519769, 65.601028, 0.000000, 90.000000, 70.599990, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "a51_floorpanel1", 0xFF242930);
    tmpobjid = CreateDynamicObject(19458, 864.529113, -11.161354, 65.571037, 0.000000, 90.000000, 70.599990, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "a51_floorpanel1", 0xFF242930);
    tmpobjid = CreateDynamicObject(19458, 873.546691, -14.336820, 65.571037, 0.000000, 90.000000, 70.599990, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "a51_floorpanel1", 0xFF242930);

    // Exterior Forest Bark Roof Camouflage (blends into Fern Ridge hillside from above!)
    tmpobjid = CreateDynamicObject(19458, 859.309204, -16.680925, 65.661048, -0.000001, 90.000007, -19.400001, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 716, "gta_tree_bevhills", "trunk3", 0x00000000);
    tmpobjid = CreateDynamicObject(19458, 861.893432, -17.591058, 65.651031, -0.000001, 90.000007, -19.400001, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 716, "gta_tree_bevhills", "trunk3", 0x00000000);
    tmpobjid = CreateDynamicObject(19458, 864.403442, -11.519769, 65.651031, 0.000007, 90.000000, 70.599983, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 716, "gta_tree_bevhills", "trunk3", 0x00000000);
    tmpobjid = CreateDynamicObject(19458, 864.529113, -11.161354, 65.621040, 0.000007, 90.000000, 70.599983, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 716, "gta_tree_bevhills", "trunk3", 0x00000000);
    tmpobjid = CreateDynamicObject(19458, 873.546691, -14.336820, 65.621040, 0.000007, 90.000000, 70.599983, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 716, "gta_tree_bevhills", "trunk3", 0x00000000);

    // ===================== CLEAN ORGANIZED INTERIOR (WIDE SPACE FOR WASHING MACHINES!) =====================
    // 1. Entry Corridor Guard Desk (tucked cleanly against west wall — walkway stays wide!)
    tmpobjid = CreateDynamicObject(1433, 858.350000, -19.850000, 62.430461, 0.000000, 0.000000, 70.600000, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "Metalox64", 0xFF3A414A);
    CreateDynamicObject(1810, 857.750000, -19.650000, 62.295513, 0.000000, 0.000000, -110.000000, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1670, 858.350000, -19.850000, 62.956516, 0.000000, 0.000000, 70.600000, -1, -1, -1, 300.00, 300.00);

    // 2. Waiting Sofa along South Inner Wall (players can chill while waiting 2-3 min for laundry!)
    tmpobjid = CreateDynamicObject(1723, 868.600000, -15.200000, 62.195312, 0.000000, 0.000000, 160.600000, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 1, 16640, "a51", "Metalox64", 0xFF262B33);

    // 3. Far-East Corner Cash/Pack Counting Desk (tucked tightly against East wall so North wall is 100% FREE!)
    tmpobjid = CreateDynamicObject(19997, 876.950000, -17.300000, 62.175319, 0.000000, 0.000000, 70.600000, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 16640, "a51", "Metalox64", 0xFF363C45);
    tmpobjid = CreateDynamicObject(19903, 877.150000, -16.850000, 62.945278, 0.000000, 0.000000, 160.400000, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 1, 16640, "a51", "Metalox64", 0x00000000);
    CreateDynamicObject(1578, 876.700000, -17.650000, 62.995273, 0.000000, 0.000000, 70.700000, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1578, 876.950000, -17.750000, 62.995273, 0.000000, 0.000000, 160.700000, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1578, 876.820000, -17.700000, 63.115268, 0.000000, 0.000000, 70.700000, -1, -1, -1, 300.00, 300.00);

    // 4. Compact Supply Cabinet tucked cleanly in Far North-East Corner (keeps entire North Wall clear!)
    tmpobjid = CreateDynamicObject(2164, 876.850000, -14.700000, 62.195312, 0.000000, 0.000000, 70.600000, -1, -1, -1, 300.00, 300.00);
    SetDynamicObjectMaterial(tmpobjid, 0, 1486, "break_bar", "CJ_bottle2", 0x00000000);
    SetDynamicObjectMaterial(tmpobjid, 1, 16640, "a51", "Metalox64", 0xFF333942);
    SetDynamicObjectMaterial(tmpobjid, 2, 16640, "a51", "a51_floorpanel1", 0xFF242930);

    // 5. Bright Overhead Industrial Ceiling Lamps (all 5 preserved for crisp visibility!)
    CreateDynamicObject(1893, 860.127624, -18.981599, 65.523529, 0.000000, 0.000000, 71.199996, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1893, 862.563842, -11.824931, 65.523529, 0.000000, 0.000000, 71.199996, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1893, 861.333190, -15.441134, 65.523529, 0.000000, 0.000000, 71.199996, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1893, 869.694519, -13.407261, 65.523529, 0.000000, 0.000000, 161.199996, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1893, 875.939575, -15.385578, 65.433532, 0.000000, 0.000000, 161.199996, -1, -1, -1, 300.00, 300.00);

    // ===================== EXTERIOR FOREST CAMOUFLAGE & SHACK =====================
    CreateDynamicObject(13360, 870.539001, -24.601600, 64.117202, 0.000000, 0.000000, -22.617166, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(12957, 864.982788, -21.085136, 62.853332, 0.000000, 0.500002, -22.299989, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(12937, 873.992004, -22.757799, 65.101600, 0.000000, 0.000000, -22.617166, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 856.918945, -17.940097, 63.610996, 0.000000, 0.000000, -19.599994, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 859.532592, -10.601466, 63.610996, 0.000000, 0.000000, -19.599994, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 858.411926, -13.747934, 63.610996, 0.000000, 0.000000, -19.599994, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 863.450805, -8.748605, 63.610996, 0.000000, 0.000000, 250.400009, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 876.054443, -13.236927, 63.610996, 0.000000, 0.000000, 250.400009, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 869.827453, -11.019594, 63.610996, 0.000000, 0.000000, 250.400009, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(639, 877.843383, -17.005567, 63.610996, 0.000000, 0.000000, 520.400024, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(635, 857.266418, -21.268178, 65.089378, -0.499989, -91.000022, 70.799957, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(635, 860.637756, -22.442184, 65.120498, -0.499989, -91.000022, 70.799957, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(635, 858.795959, -21.832542, 65.103050, -0.499989, -91.000022, 70.799957, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1361, 858.366577, -22.438528, 62.951499, 0.000000, 0.000000, -24.000007, -1, -1, -1, 300.00, 300.00);
    CreateDynamicObject(1361, 856.523864, -21.880939, 63.061485, 0.000000, 0.000000, -24.000007, -1, -1, -1, 300.00, 300.00);

    print("[Green Line Mapping] Private Underground Laundry Hideout (Solid Walls + Spacious Bay) loaded.");
    return 1;
}
