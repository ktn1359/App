//  GET /discover                 -> device info (JSON)
//  GET /setlocation?name=Kitchen -> save install location
const char LOCATION_FILE[] = "/location.txt";

String readLocation()
{
    File f = LittleFS.open(LOCATION_FILE, "r");
    if (!f) return String();
    String s = f.readString();
    f.close();
    return s;
}

void handleSetLocation()
{
    String name = server.arg("name");
    name.replace("\"", "");
    name.replace("\\", "");
    name.replace("\r", " ");
    name.replace("\n", " ");

    if (!server.hasArg("name") || name.length() > 60)
    {
        server.send(400, "text/plain", "Bad name");
        return;
    }

    File f = LittleFS.open(LOCATION_FILE, "w");
    if (!f)
    {
        server.send(500, "text/plain", "FS error");
        return;
    }
    f.print(name);
    f.close();
    server.send(200, "text/plain", "OK");
}

void handleDiscover()
{
    String json;
    json.reserve(256 + MAX_TIMERS * 100);

    json += "{\"device\":\"" + String(config.deviceName);
    json += "\",\"group\":\"" + String(config.groupId);
    json += "\",\"location\":\"" + readLocation();
    json += "\",\"ip\":\"" + WiFi.localIP().toString();
    json += "\",\"mac\":\"" + WiFi.macAddress();
    json += "\",\"fw\":\"" + String(FW_VERSION_MAJOR) + "." + String(FW_VERSION_MINOR) + "." + String(FW_VERSION_BUILD);
    json += "\",\"hw_type\":" + String(DEVICE_TYPE_CODE);
    json += ",\"chip\":\"ESP8266-" + String(ESP.getChipId(), HEX);
    json += "\",\"flash_kb\":" + String(ESP.getFlashChipRealSize() / 1024);
    json += ",\"i2c\":\"" + String(mcpOk ? "OK" : "FAIL");

    json += "\",\"relays\":[";
    for (byte i = 0; i < TOUCH_COUNT; i++)
    {
        if (i) json += ',';
        json += relayState[i] ? '1' : '0';
    }

    json += "],\"timers\":[";
    bool first = true;
    for (uint8_t i = 0; i < MAX_TIMERS; i++)
    {
        Timer &t = timers[i];
        if (!t.enabled) continue;
        if (!first) json += ',';
        first = false;

        json += "{\"relay\":" + String(t.relayIndex + 1);
        json += ",\"blinker\":" + String(t.mode == TIMER_MODE_BLINKER ? 1 : 0);
        json += ",\"hour\":" + String(t.hour);
        json += ",\"minute\":" + String(t.minute);
        json += ",\"duration\":" + String(t.durationSeconds);
        json += '}';
    }
    json += "]}";

    server.send(200, "application/json", json);
}

//  GET /allrelay?state=1|0  -> all relays ON / OFF (installer test)
void handleAllRelay()
{
    String state = server.arg("state");

    if (state != "0" && state != "1")
    {
        server.send(400, "text/plain", "Bad state");
        return;
    }

    for (byte i = 0; i < TOUCH_COUNT; i++)
        cancelAutomationForRelay(i);

    if (state == "1")
        allRelayOn();
    else
        allRelayOff();

    server.send(200, "text/plain", "OK");
}
