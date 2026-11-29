#include <YSI/y_hooks>

#define send->%0(%1) SendClientMessageEx(%0,X11_LIGHTBLUE,"RENT:"WHITE""%1)
#define put->%0(%1,%2) RentPoint[%1][%0] = %2
#define get->%0(%1) RentPoint[%1][%0]
#define refresh->Rent(%0) Refresh_RentPoint(%0)
#define delete->Rent(%0) Delete_RentPoint(%0)
#define save->Rent(%0) Save_RentPoint(%0)
#define fmt->%0(%1) format(%0, sizeof(%0), %1)
#define clear->%0() %0[0] = EOS

#define KHUSUS_ADMIN_LEVEL_5 if (AccountData[playerid][pAdmin] < 5) return PermissionError(playerid);

hook OnGameModeInitEx() {
    mysql_pquery(g_iHandle, "SELECT * FROM `rentpoint`", "RentPoint_Load", "");
    return 1;
}

CMD:createrental(playerid, params[]) {

    KHUSUS_ADMIN_LEVEL_5

    static
        createID;

    createID = CreateRentPoint(playerid);

    if (createID == -1)
        return SendErrorMessage(playerid, "Maximum rent point has been reached the server limit!");

    send->playerid("Successfully created rent point, ID: %d", createID);
    return 1;
}


CMD:editrental(playerid, params[]) {

    KHUSUS_ADMIN_LEVEL_5

    new 
        editID, editType[24], editValue[128];

    if (sscanf(params, "is[24]S()[128]", editID, editType, editValue))
        return SendSyntaxMessage(playerid, "/editrental [rentid] [list]"), SendClientMessage(playerid, COLOR_WHITE, GREEN"LIST:"WHITE" pos, spawn");

    if (editID < 0 || editID >= MAX_RENT_POINT || !get->rentExists(editID))
        return SendErrorMessage(playerid, "Invalid Rent ID");

    if (!strcmp(editType, "pos", true)) {
        new 
            Float:editRentX, Float:editRentY, Float:editRentZ;

        GetPlayerPos(playerid, editRentX, editRentY, editRentZ);

        put->rentPosX(editID, editRentX);
        put->rentPosY(editID, editRentY);
        put->rentPosZ(editID, editRentZ);

        refresh->Rent(editID);
        save->Rent(editID);

        send->playerid(" Sukses mengedit posisi rental point ID: %d", editID);
    } else if (!strcmp(editType, "spawn", true)) {
        new Float:pos[4];
        GetPlayerPos(playerid, pos[0], pos[1], pos[2]);
        GetPlayerFacingAngle(playerid, pos[3]);

        RentPoint[editID][rentSpawn][0] = pos[0];
        RentPoint[editID][rentSpawn][1] = pos[1];
        RentPoint[editID][rentSpawn][2] = pos[2];
        RentPoint[editID][rentSpawn][3] = pos[3];

        refresh->Rent(editID);
        save->Rent(editID);
        
        send->playerid(" Sukses mengedit spawn rental point ID: %d", editID);
    }
    return 1;
}

CMD:managerental(playerid, params[]) {

    KHUSUS_ADMIN_LEVEL_5

    new 
        srentID;

    if (sscanf(params, "i", srentID))
        return SendSyntaxMessage(playerid, "/managerental [rental point ID]");

    if (srentID < 0 || srentID >= MAX_RENT_POINT || !get->rentExists(srentID))
        return SendErrorMessage(playerid, "Invalid Rent ID");

    ShowRentCarMenu(playerid, srentID);
    return 1;
}

CMD:deleterental(playerid, params[]) {

    KHUSUS_ADMIN_LEVEL_5

    new 
        deleteRentID, deleteLimit;

    if (sscanf(params, "ii", deleteRentID, deleteLimit))
        return SendSyntaxMessage(playerid, "/deleterental [rental point ID] [1-5]");

    if (deleteRentID < 0 || deleteRentID >= MAX_RENT_POINT || !get->rentExists(deleteRentID))
        return SendErrorMessage(playerid, "Invalid Rent ID");

    if (deleteLimit < 1 || deleteLimit > MAX_RENT_LIST)
        return SendErrorMessage(playerid, "Slot yang dihapus harus antara 1 sampai %d.", MAX_RENT_LIST);

    new idx = deleteLimit - 1;
    RentPoint[deleteRentID][rentList][idx] = 0;
    RentPoint[deleteRentID][rentPrice][idx] = 0;
    save->Rent(deleteRentID);
    send->playerid("Sukses menghapus slot %d pada rental point ID: %d", deleteLimit, deleteRentID);
    return 1;
}


ShowRentCarMenu(playerid, showRentID) {
    new 
        kszk_Output[512];

    fmt->kszk_Output("Name\tPrice\n");
    for (new i ; i < MAX_RENT_LIST; i ++) {
        if (RentPoint[showRentID][rentList][i] > 0) {
            format(kszk_Output, sizeof(kszk_Output), "%s%d. %s\t%s\n", kszk_Output, i + 1, GetVehicleNameByModel(RentPoint[showRentID][rentList][i]), FormatNumber(RentPoint[showRentID][rentPrice][i]));
        } else {
            format(kszk_Output, sizeof(kszk_Output), "%s%d. Kosong\t$0\n", kszk_Output, i + 1);
        }
    }

    SetPVarInt(playerid, "holdingRentID", showRentID);
    Dialog_Show(playerid, rentEdit, DIALOG_STYLE_TABLIST_HEADERS, "Edit Rent Car", kszk_Output, "Edit", "Close");
    return 1;
}

Dialog:rentEdit(playerid, response, listitem, inputtext[])  {
    KHUSUS_ADMIN_LEVEL_5
    if (!response)  {
        SetPVarInt(playerid, "holdingRentID", -1);
        SetPVarInt(playerid, "holdingSelectedItem", -1);
        SetPVarInt(playerid, "holdingRentModel", -1);
        return 0;
    }

    if (listitem < 0 || listitem >= MAX_RENT_LIST)
        return SendErrorMessage(playerid, "Slot item rental tidak valid.");

    SetPVarInt(playerid, "holdingSelectedItem", listitem);
    Dialog_Show(playerid, rentEditName, DIALOG_STYLE_INPUT, "Put Rent Car", "Put vehicle Model/Name below to put into Rent List\n(Example: 400 or Bravura)", "Select", "Back");    
    return 1;
}

Dialog:rentEditName(playerid, response, listitem, inputtext[]) {
    KHUSUS_ADMIN_LEVEL_5
    if (!response)
        return ShowRentCarMenu(playerid, GetPVarInt(playerid, "holdingRentID"));

    new model = GetVehicleModelByName(inputtext);
    if (model < 400 || model > 611)
        return SendErrorMessage(playerid, "Invalid Vehicle ID"), Dialog_Show(playerid, rentEditName, DIALOG_STYLE_INPUT, "Put Rent Car" , "Put vehicle Model/Name below to put into Rent List\n(Example: 400 or Bravura)", "Select", "Back");    
    
    SetPVarInt(playerid, "holdingRentModel", model);
    Dialog_Show(playerid, rentEditPrice, DIALOG_STYLE_INPUT, "Edit Rent Price", "Please put a price for vehicle %s\n(Example: $200 or 200)", "Done", "Back", GetVehicleNameByModel(model));
    return 1;
}

Dialog:rentEditPrice(playerid, response, listitem, inputtext[]) {
    KHUSUS_ADMIN_LEVEL_5
    if (!response) 
        return Dialog_Show(playerid, rentEditName, DIALOG_STYLE_INPUT, "Put Rent Car" , "Put vehicle Model/Name below to put into Rent List\n(Example: 400 or Bravura)", "Select", "Back");    

    if (!isnull(inputtext) && inputtext[0] == '$') {
        strdel(inputtext, 0, 1);
    }

    new priceVal = strval(inputtext);
    if (isnull(inputtext) || !IsNumeric(inputtext) || priceVal < 1 || priceVal > 50000)
        return SendErrorMessage(playerid, "Invalid Price Number ($1 - $50,000)."), Dialog_Show(playerid, rentEditPrice, DIALOG_STYLE_INPUT, "Edit Rent Price", "Please put a price for vehicle %s\n(Example: $200 or 200)", "Done", "Back", GetVehicleNameByModel(GetPVarInt(playerid, "holdingRentModel")));

    new 
        carRentID = GetPVarInt(playerid, "holdingRentID"),
        carRentIdx = GetPVarInt(playerid, "holdingSelectedItem"),
        carRentModel = GetPVarInt(playerid, "holdingRentModel");

    if (carRentID < 0 || carRentID >= MAX_RENT_POINT || !get->rentExists(carRentID) || carRentIdx < 0 || carRentIdx >= MAX_RENT_LIST || carRentModel < 400 || carRentModel > 611)
        return SendErrorMessage(playerid, "Data rental atau slot tidak valid.");

    RentPoint[carRentID][rentList][carRentIdx] = carRentModel;
    RentPoint[carRentID][rentPrice][carRentIdx] = priceVal;

    save->Rent(carRentID);

    send->playerid("Sukses memsukan mobil, mengembalikan ke rental menu...");
    ShowRentCarMenu(playerid, carRentID);
    return 1;
}

CMD:deleterent(playerid, params[]) {

    KHUSUS_ADMIN_LEVEL_5

    new 
        deleteID;

    if (sscanf(params, "i", deleteID))
        return SendSyntaxMessage(playerid, "/deleterent [rentid]");

    if (deleteID < 0 || deleteID >= MAX_RENT_POINT || !get->rentExists(deleteID))
        return SendErrorMessage(playerid, "Invalid Rent ID");

    delete->Rent(deleteID);
    send->playerid("Sukses menghapus rental dengan ID: %d", deleteID);
    return 1;
}
CMD:rentveh(playerid, params[]) {
    if (GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
        return SendErrorMessage(playerid, "Anda harus turun dari kendaraan untuk menggunakan perintah ini");

    new 
        nearestID;

    if (PlayerPunyaRental(playerid))
        return SendErrorMessage(playerid, "Anda sudah memiliki kendaraan sewa.");


    if ((nearestID = GetNearestRentalPoint(playerid)) != -1) {
        if (RentPoint[nearestID][rentSpawn][0] == 0.0 && RentPoint[nearestID][rentSpawn][1] == 0.0 && RentPoint[nearestID][rentSpawn][2] == 0.0 && RentPoint[nearestID][rentSpawn][3] == 0.0) return SendErrorMessage(playerid, "Tempat untuk spawn kendaraan pada rental ini belum diset");
        else return GiveRentalMenu(playerid, nearestID);
    }

    SendErrorMessage(playerid, "Anda tidak dekat dengan Rental Point apapun.");
    return 1;
}

static PlayerPunyaRental(playerid) {
    foreach (new i : DynamicVehicles) {
        if (VehicleData[i][cRentOwned] == PlayerData[playerid][pID])
            return 1;
    }
    return 0;
}

static gRent_SlotMap[MAX_PLAYERS][MAX_RENT_LIST];

static GiveRentalMenu(plrID, xrentID) {
    new
        combineString[1024],
        shown = 0;

    SetPVarInt(plrID, "holdingRentID", xrentID);

    fmt->combineString("Nama\tHarga / Jam\n");
    for (new i = 0; i < MAX_RENT_LIST; i ++) {
        new mdl = RentPoint[xrentID][rentList][i];
        new prc = RentPoint[xrentID][rentPrice][i];
        if (mdl >= 400 && mdl <= 611 && prc >= 1) {
            gRent_SlotMap[plrID][shown++] = i;
            fmt->combineString("%s%s\t%s\n", combineString, GetVehicleNameByModel(mdl), FormatNumber(prc));
        }
    }
    if (shown == 0) {
        return SendErrorMessage(plrID, "Belum ada kendaraan tersedia di titik rental ini.");
    }
    Dialog_Show(plrID, RentCar, DIALOG_STYLE_TABLIST_HEADERS, "Rental Menu", combineString, "Select", "Back");
    return 1;
}

static CreateRentPoint(plrID) {
    static 
        Float:prentPosX, Float:prentPosY, Float:prentPosZ;

    if (GetPlayerPos(plrID, prentPosX, prentPosY, prentPosZ)) {
        for (new i; i != MAX_RENT_POINT; i ++) if (!RentPoint[i][rentExists]) {

            put->rentExists(i, true);
            put->rentPosX(i, prentPosX);
            put->rentPosY(i, prentPosY);
            put->rentPosZ(i, prentPosZ);
            RentPoint[i][rentSpawn][0] = 0.0;
            RentPoint[i][rentSpawn][1] = 0.0;
            RentPoint[i][rentSpawn][2] = 0.0;
            RentPoint[i][rentSpawn][3] = 0.0;

            //RentPoint[i][rentIcon] = 1239;
            new 
                rentQuery[128];

            format(rentQuery, sizeof(rentQuery), "INSERT INTO `rentpoint` (`PosX`, `PosY`, `PosZ`) VALUES (0.0, 0.0, 0.0)");
            mysql_tquery(g_iHandle, rentQuery, "OnRentPointCreated", "i", i);

            refresh->Rent(i);
            return i;
        }
    }
    return -1;
}

Dialog:RentCar(playerid, response, listitem, inputtext[]) {
    if (!response) {
        SetPVarInt(playerid, "holdingRentID", -1);
        SetPVarInt(playerid, "holdingSelectedItem", -1);
        return 0;
    }

    new selectedRentID = GetPVarInt(playerid, "holdingRentID");
    if (selectedRentID < 0 || selectedRentID >= MAX_RENT_POINT || !get->rentExists(selectedRentID))
        return SendErrorMessage(playerid, "Titik rental tidak valid.");

    if (listitem < 0 || listitem >= MAX_RENT_LIST)
        return SendErrorMessage(playerid, "Pilihan kendaraan tidak valid.");

    new realSlot = gRent_SlotMap[playerid][listitem];
    if (realSlot < 0 || realSlot >= MAX_RENT_LIST || RentPoint[selectedRentID][rentList][realSlot] < 400 || RentPoint[selectedRentID][rentPrice][realSlot] < 1)
        return SendErrorMessage(playerid, "Slot kendaraan rental tidak valid.");

    SetPVarInt(playerid, "holdingSelectedItem", realSlot);
    Dialog_Show(playerid, RentConfirm, DIALOG_STYLE_INPUT, "Sewa Kendaraan", "Tolong masukkan berapa jam anda ingin menyewa kendaraan %s (1-5)", "Oke", "Cancel", GetVehicleNameByModel(RentPoint[selectedRentID][rentList][realSlot]));
    return 1;
}

Dialog:RentConfirm(playerid, response, listitem, inputtext[])
{
    if(response)
    {
        new rentid = GetPVarInt(playerid, "holdingRentID");
        new sel = GetPVarInt(playerid, "holdingSelectedItem");
        if (rentid < 0 || rentid >= MAX_RENT_POINT || sel < 0 || sel >= MAX_RENT_LIST)
            return SendErrorMessage(playerid, "Data rental tidak valid.");

        if (isnull(inputtext) || !IsNumeric(inputtext))
            return Dialog_Show(playerid, RentConfirm, DIALOG_STYLE_INPUT, "Sewa Kendaraan", "Tolong masukkan angka jam sewa (1-5) untuk %s", "Oke", "Cancel", GetVehicleNameByModel(RentPoint[rentid][rentList][sel]));

        new value = strval(inputtext);
        if (value <= 0 || value > 5)
            return Dialog_Show(playerid, RentConfirm, DIALOG_STYLE_INPUT, "Sewa Kendaraan", "Tolong masukkan berapa jam anda ingin menyewa kendaraan %s (1-5)", "Oke", "Cancel", GetVehicleNameByModel(RentPoint[rentid][rentList][sel])), SendErrorMessage(playerid, "Minimal jam sewa yaitu 1 jam dan maksimal yaitu 5 jam");

        SetPVarInt(playerid, "Rent_Time", value);
        Dialog_Show(playerid, RentVehicle, DIALOG_STYLE_MSGBOX, "Rental Kendaraan", WHITE"Apakah anda akan menyewa kendaran selama "YELLOW"%d jam\n\n"WHITE"Jumlah tagihan: "GREEN"%s.", "Ya", "Tidak", value, FormatNumber((value * RentPoint[rentid][rentPrice][sel])));
    }
    return 1;
}

Dialog:RentVehicle(playerid, response, listitem, inputtext[])
{
    if(response)
    {
        if (!SQL_IsCharacterLogged(playerid) || !IsPlayerSpawned(playerid) || GetPlayerState(playerid) != PLAYER_STATE_ONFOOT)
            return SendErrorMessage(playerid, "Kamu harus sedang berjalan kaki untuk menyewa kendaraan.");

        if (PlayerPunyaRental(playerid))
            return SendErrorMessage(playerid, "Anda sudah memiliki kendaraan sewa.");

        new rentid = GetPVarInt(playerid, "holdingRentID");
        new selectedItem = GetPVarInt(playerid, "holdingSelectedItem");
        new time = GetPVarInt(playerid, "Rent_Time");

        if (rentid < 0 || rentid >= MAX_RENT_POINT || !get->rentExists(rentid) || GetNearestRentalPoint(playerid) != rentid)
            return SendErrorMessage(playerid, "Kamu terlalu jauh dari titik rental tersebut!");

        if (selectedItem < 0 || selectedItem >= MAX_RENT_LIST || time < 1 || time > 5)
            return SendErrorMessage(playerid, "Durasi atau pilihan kendaraan sewa tidak valid.");

        new model = RentPoint[rentid][rentList][selectedItem];
        new unitPrice = RentPoint[rentid][rentPrice][selectedItem];
        if (model < 400 || model > 611 || unitPrice < 1)
            return SendErrorMessage(playerid, "Kendaraan rental sedang tidak tersedia.");

        new prices = unitPrice * time;
        if (prices < 1 || GetMoney(playerid) < prices)
        {
            SendErrorMessage(playerid, "Uang Anda tidak cukup untuk menyewa kendaraan ini (butuh %s).", FormatNumber(prices));
            return GiveRentalMenu(playerid, rentid);
        }

        new id = Vehicle_Create(0, model, RentPoint[rentid][rentSpawn][0], RentPoint[rentid][rentSpawn][1], RentPoint[rentid][rentSpawn][2], RentPoint[rentid][rentSpawn][3], random(255), random(255), 0, GREEN"RENTAL");

        if(id == cellmin || id < 0)
            return SendErrorMessage(playerid, "The server has reached the limit for dynamic vehicles.");

        VehicleData[id][cRentTime] = (3600 * time);
        VehicleData[id][cRentOwned] = PlayerData[playerid][pID];
        VehicleData[id][cRent] = 1;

        PutPlayerInVehicleEx(playerid, VehicleData[id][cVehicle], 0);

        GiveMoney(playerid, -prices);

        Vehicle_Save(id);

        new vehName[32];
        GetVehicleNameByVehicle(VehicleData[id][cVehicle], vehName);
        DeletePVar(playerid, "Rent_Time");
        SetPVarInt(playerid, "holdingRentID", -1);
        SetPVarInt(playerid, "holdingSelectedItem", -1);
        SendServerMessage(playerid,"Anda telah menyewa kendaraan "CYAN"%s"WHITE" dengan jangka waktu "YELLOW"%d jam (%s).", vehName, time, FormatNumber(prices));
        SendServerMessage(playerid,"Anda di perbolehkan menggunakan perintah "YELLOW"/v engine "WHITE"dan "YELLOW"/v lock");
        SendServerMessage(playerid,"Jika kendaraan sewa meledak, kendaraan akan otomatis hilang dan anda harus menyewa kendaraan baru lagi");
    }
    return 1;
}


Function: OnRentPointCreated(rentid) {
    put->rentID(rentid, cache_insert_id());
    save->Rent(rentid);
    return 1;
}

Function:RentPoint_Load() {
    new rows = cache_num_rows();
    if (rows > MAX_RENT_POINT) rows = MAX_RENT_POINT;

    for (new rentid = 0; rentid < rows; rentid ++) {
        cache_get_value_int(rentid, "ID", RentPoint[rentid][rentID]);
        put->rentExists(rentid, true);
        cache_get_value_float(rentid, "PosX", RentPoint[rentid][rentPosX]);
        cache_get_value_float(rentid, "PosY", RentPoint[rentid][rentPosY]);
        cache_get_value_float(rentid, "PosZ", RentPoint[rentid][rentPosZ]);
        cache_get_value_float(rentid, "Spawn_0", RentPoint[rentid][rentSpawn][0]);
        cache_get_value_float(rentid, "Spawn_1", RentPoint[rentid][rentSpawn][1]);
        cache_get_value_float(rentid, "Spawn_2", RentPoint[rentid][rentSpawn][2]);
        cache_get_value_float(rentid, "Spawn_3", RentPoint[rentid][rentSpawn][3]);
        
        cache_get_value_int(rentid, "RentList_0", RentPoint[rentid][rentList][0]);
        cache_get_value_int(rentid, "RentList_1", RentPoint[rentid][rentList][1]);
        cache_get_value_int(rentid, "RentList_2", RentPoint[rentid][rentList][2]);
        cache_get_value_int(rentid, "RentList_3", RentPoint[rentid][rentList][3]);
        cache_get_value_int(rentid, "RentList_4", RentPoint[rentid][rentList][4]);

        cache_get_value_int(rentid, "RentPrice_0", RentPoint[rentid][rentPrice][0]);
        cache_get_value_int(rentid, "RentPrice_1", RentPoint[rentid][rentPrice][1]);
        cache_get_value_int(rentid, "RentPrice_2", RentPoint[rentid][rentPrice][2]);
        cache_get_value_int(rentid, "RentPrice_3", RentPoint[rentid][rentPrice][3]);
        cache_get_value_int(rentid, "RentPrice_4", RentPoint[rentid][rentPrice][4]);
        refresh->Rent(rentid);
    }
    printf("*** [GL:RP Database: Loaded] rent point data loaded (%d count)", rows);
    return 1;
}

static Refresh_RentPoint(rentid) {

    if (!get->rentExists(rentid))
        return -1;


    // if (IsValidDynamicPickup(RentPoint[rentid][rentObj]))
    DestroyDynamicPickup(RentPoint[rentid][rentObj]);

    if (IsValidDynamic3DTextLabel(get->rentText(rentid)))
        DestroyDynamic3DTextLabel(get->rentText(rentid));

    new 
        rentFmt[128];


    fmt->rentFmt("[ID:%d] Rent Vehicle\nType "YELLOW"\"/rentveh\""WHITE" for rent your own vehicle!", rentid);
    put->rentText(rentid, CreateDynamic3DTextLabel(rentFmt, COLOR_WHITE, get->rentPosX(rentid), get->rentPosY(rentid), get->rentPosZ(rentid), 15.0));
    RentPoint[rentid][rentObj] = CreateDynamicPickup(1239, 23, RentPoint[rentid][rentPosX], RentPoint[rentid][rentPosY], RentPoint[rentid][rentPosZ]);
    return 1;
}

static Save_RentPoint(rentid) {
    new 
        rentQuery[512];

    if (!get->rentExists(rentid))
        return -1;

    format(rentQuery, sizeof(rentQuery), "UPDATE `rentpoint` SET `PosX` = '%.4f', `PosY` = '%.4f', `PosZ` = '%.4f'",
        get->rentPosX(rentid),
        get->rentPosY(rentid),
        get->rentPosZ(rentid)
    );

    for (new i = 0; i < 4; i ++) {
        format(rentQuery, sizeof(rentQuery), "%s, `Spawn_%d` = '%.4f'", rentQuery, i, RentPoint[rentid][rentSpawn][i]);
    }

    for (new i; i < MAX_RENT_LIST; i ++) {
        format(rentQuery, sizeof(rentQuery), "%s, `RentList_%d` = '%d', `RentPrice_%d` = '%d'", rentQuery, i, RentPoint[rentid][rentList][i], i, RentPoint[rentid][rentPrice][i]);
    }

    format(rentQuery, sizeof(rentQuery), "%s WHERE `ID` = '%d'",
        rentQuery,
        get->rentID(rentid)
    );
    mysql_tquery(g_iHandle, rentQuery);
    return 1;
}

static Delete_RentPoint(rentid) {
    new 
        rentQuery[64];

    if (!get->rentExists(rentid))
        return -1;

    DestroyDynamicPickup(get->rentObj(rentid));
    DestroyDynamic3DTextLabel(get->rentText(rentid));

    format(rentQuery, sizeof(rentQuery), "DELETE FROM `rentpoint` WHERE `ID` = '%d'", get->rentID(rentid));
    mysql_tquery(g_iHandle, rentQuery);

    new dummyOnDummy[rentPoint];
    RentPoint[rentid] = dummyOnDummy;

    put->rentExists(rentid, false);
    return 1;
}

GetNearestRentalPoint(playerid) {
    for (new i;  i < MAX_RENT_POINT; i ++) if (get->rentExists(i)) {
        if (IsPlayerInRangeOfPoint(playerid, 3.0, get->rentPosX(i), get->rentPosY(i), get->rentPosZ(i)))
            return i;
    }
    return -1;
}