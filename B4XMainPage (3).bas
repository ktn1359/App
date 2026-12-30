' Shared by B4A and B4i (B4XPages). Replace the code of B4XMainPage with this.
' B4A libraries: B4XPages, XUI, OkHttpUtils2, JSON, JavaObject
' B4i libraries: B4XPages, iXUI, iNetwork, iHttpUtils2, iJSON
Sub Class_Globals
	Private Root As B4XView
	Private xui As XUI
	Private Pending As Int
	Private Const MAX_PARALLEL As Int = 30
	Private Found As Map
	Private Expected As Int
	Private sv As ScrollView
	Private RowLabels As Map
	#If B4A
	Private txtCount, txtIp As EditText
	Private btnScan As Button
	Private lblStatus As Label
	#Else
	Private txtCount, txtIp As TextField
	Private btnScan As Button
	Private lblStatus As Label
	Private Server As ServerSocket
	#End If
End Sub

Public Sub Initialize
	Found.Initialize
	RowLabels.Initialize
End Sub

Private Sub B4XPage_Created (Root1 As B4XView)
	Root = Root1
	Root.Color = xui.Color_White
	txtCount.Initialize("txtCount")
	txtIp.Initialize("txtIp")
	lblStatus.Initialize("")
	#If B4A
	txtCount.InputType = txtCount.INPUT_TYPE_NUMBERS
	txtCount.Hint = "تعداد دستگاهها (اختیاری)"
	txtCount.TextColor = Colors.Black
	txtIp.Hint = "IP گوشی (خودکار)"
	txtIp.TextColor = Colors.Black
	lblStatus.TextColor = Colors.Black
	btnScan.Initialize("btnScan")
	#Else
	txtCount.HintText = "تعداد دستگاهها (اختیاری)"
	txtIp.HintText = "IP گوشی (خودکار)"
	btnScan.Initialize("btnScan", btnScan.STYLE_SYSTEM)
	lblStatus.Multiline = True
	Server.Initialize(0, "Server")
	#End If
	btnScan.Text = "scan_new_device"
	Dim w As Int = Root.Width - 20dip
	Root.AddView(txtCount, 10dip, 10dip, w, 50dip)
	Root.AddView(txtIp, 10dip, 65dip, w, 50dip)
	Root.AddView(btnScan, 10dip, 120dip, w, 55dip)
	Root.AddView(lblStatus, 10dip, 180dip, w, 45dip)
	#If B4A
	sv.Initialize(Root.Height - 230dip)
	#Else
	sv.Initialize("sv", w, Root.Height - 230dip)
	#End If
	Root.AddView(sv, 0, 230dip, Root.Width, Root.Height - 230dip)
	ShowMyIp
End Sub

Private Sub GetIps As String
	Dim manual As String = txtIp.Text.Trim
	If manual <> "" Then Return manual
	#If B4A
	Dim jo As JavaObject = Me
	Return jo.RunMethod("localIps", Null)
	#Else
	Dim ip As String = Server.GetMyWifiIP
	'iPhone hotspot
	If ip = "127.0.0.1" Then ip = "172.20.10.1"
	Return ip
	#End If
End Sub

Private Sub ShowMyIp
	Dim ips As String = GetIps
	If txtIp.Text.Trim <> "" Then Return
	If ips = "" Then ips = "وصل نیست"
	#If B4A
	txtIp.Hint = "IP گوشی: " & ips
	#Else
	txtIp.HintText = "IP گوشی: " & ips
	#End If
End Sub

Private Sub B4XPage_Foreground
	ShowMyIp
End Sub

Private Sub btnScan_Click
	Dim ips As String = GetIps
	If ips.Contains(".") = False Then
		lblStatus.Text = "به WiFi وصل شوید یا Hotspot را روشن کنید"
		Return
	End If
	btnScan.Enabled = False
	Found.Initialize
	Dim content As B4XView = sv.Panel
	content.RemoveAllViews
	SetContentHeight(0)
	RowLabels.Initialize
	Expected = 0
	If IsNumber(txtCount.Text) Then Expected = txtCount.Text
	lblStatus.Text = "اسکن: " & ips.Replace(";", "  ")
	For attempt = 1 To 2
		For Each ip As String In Regex.Split(";", ips)
			Dim prefix As String = ip.SubString2(0, ip.LastIndexOf(".") + 1)
			For i = 1 To 254
				Do While Pending >= MAX_PARALLEL
					Sleep(20)
				Loop
				If Done Then Exit
				If prefix & i <> ip Then
					Dim j As HttpJob
					j.Initialize("disc", Me)
					j.Download("http://" & prefix & i & "/discover")
					j.GetRequest.Timeout = 2000
					Pending = Pending + 1
				End If
			Next
		Next
		Do While Pending > 0
			Sleep(50)
		Loop
		If Done Then Exit
	Next
	btnScan.Enabled = True
	lblStatus.Text = "پایان: " & Found.Size & " دستگاه پیدا شد" & CRLF & "IP گوشی: " & ips
End Sub

Private Sub Done As Boolean
	Return Expected > 0 And Found.Size >= Expected
End Sub

Private Sub JobDone (Job As HttpJob)
	If Job.JobName = "test" Then
		TestDone(Job)
		Return
	End If
	Pending = Pending - 1
	If Job.Success Then
		Try
			Dim jp As JSONParser
			jp.Initialize(Job.GetString)
			Dim m As Map = jp.NextObject
			Dim mac As String = m.Get("mac")
			If mac <> "null" And Found.ContainsKey(mac) = False And Done = False Then
				Found.Put(mac, m)
				AddRow(m)
			End If
		Catch
			Log(LastException)
		End Try
	End If
	Job.Release
End Sub

Private Sub SetContentHeight (h As Int)
	#If B4I
	sv.ContentHeight = h
	#End If
	sv.Panel.Height = h
End Sub

Private Sub AddRow (m As Map)
	Dim number As Int = Found.Size
	Dim top As Int = (number - 1) * 130dip
	Dim w As Int = Root.Width
	Dim content As B4XView = sv.Panel

	Dim lbl As Label
	lbl.Initialize("")
	#If B4I
	lbl.Multiline = True
	#End If
	content.AddView(lbl, 10dip, top, w - 20dip, 75dip)
	Dim x As B4XView = lbl
	x.TextColor = xui.Color_Black
	RowLabels.Put(m.Get("mac"), x)

	Dim bTest, bInfo As Button
	#If B4A
	bTest.Initialize("btnTest")
	bInfo.Initialize("btnInfo")
	#Else
	bTest.Initialize("btnTest", bTest.STYLE_SYSTEM)
	bInfo.Initialize("btnInfo", bInfo.STYLE_SYSTEM)
	#End If
	bTest.Text = "تست دستگاه"
	bInfo.Text = "مشخصات"
	bTest.Tag = m.Get("mac")
	bInfo.Tag = m.Get("mac")
	content.AddView(bTest, 10dip, top + 75dip, w / 2 - 15dip, 48dip)
	content.AddView(bInfo, w / 2 + 5dip, top + 75dip, w / 2 - 15dip, 48dip)

	ShowRow(m, number)
	SetContentHeight(number * 130dip)
End Sub

Private Sub ShowRow (m As Map, number As Int)
	Dim x As B4XView = RowLabels.Get(m.Get("mac"))
	x.Tag = number
	x.Text = number & ") " & m.Get("device") & "  " & m.Get("location") & CRLF & m.Get("ip") & CRLF & RelayText(m)
End Sub

Private Sub btnTest_Click
	Dim b As Button = Sender
	Dim m As Map = Found.Get(b.Tag)
	Dim relays As List = m.Get("relays")
	'any relay on -> all off, otherwise all on
	Dim state As Int = 1
	For i = 0 To relays.Size - 1
		If relays.Get(i) = 1 Then state = 0
	Next
	Dim j As HttpJob
	j.Initialize("test", Me)
	j.Tag = Array(m.Get("mac"), state)
	j.Download("http://" & m.Get("ip") & "/allrelay?state=" & state)
	j.GetRequest.Timeout = 3000
End Sub

Private Sub TestDone (Job As HttpJob)
	Dim info() As Object = Job.Tag
	If Job.Success = False Then
		xui.MsgboxAsync("دستگاه پاسخ نداد", "تست دستگاه")
	Else If Found.ContainsKey(info(0)) Then
		Dim m As Map = Found.Get(info(0))
		Dim relays As List = m.Get("relays")
		For i = 0 To relays.Size - 1
			relays.Set(i, info(1))
		Next
		Dim x As B4XView = RowLabels.Get(info(0))
		ShowRow(m, x.Tag)
	End If
	Job.Release
End Sub

Private Sub btnInfo_Click
	Dim b As Button = Sender
	xui.MsgboxAsync(Details(Found.Get(b.Tag)), "مشخصات دستگاه")
End Sub

Private Sub RelayText (m As Map) As String
	Dim relays As List = m.Get("relays")
	Dim result As String = ""
	For i = 0 To relays.Size - 1
		Dim state As String = "خاموش"
		If relays.Get(i) = 1 Then state = "روشن"
		result = result & (i + 1) & ":" & state & "  "
	Next
	Return result
End Sub

Private Sub Details (m As Map) As String
	Dim relays As List = m.Get("relays")
	Dim d As String = "نام: " & m.Get("device") & CRLF & "محل نصب: " & m.Get("location")
	d = d & CRLF & "IP: " & m.Get("ip") & CRLF & "MAC: " & m.Get("mac")
	d = d & CRLF & "Firmware: " & m.Get("fw")
	d = d & CRLF & "سخت‌افزار: " & m.Get("chip") & "  type " & m.Get("hw_type") & "  flash " & m.Get("flash_kb") & "KB"
	d = d & CRLF & "I2C: " & m.Get("i2c")
	d = d & CRLF & "تعداد رله: " & relays.Size & CRLF & RelayText(m)
	Dim items As List = m.Get("timers")
	d = d & CRLF & "تایمرهای فعال: " & items.Size
	For Each t As Map In items
		'device stores UTC
		Dim hh As Int = t.Get("hour")
		Dim mm As Int = t.Get("minute")
		Dim total As Int = (hh * 60 + mm + Round(DateTime.TimeZoneOffset * 60) + 1440) Mod 1440
		Dim kind As String = "تایمر"
		If t.Get("blinker") = 1 Then kind = "چشمک‌زن"
		d = d & CRLF & "رله " & t.Get("relay") & " - " & kind & " - " & NumberFormat(Floor(total / 60), 2, 0) & ":" & NumberFormat(total Mod 60, 2, 0) & " - مدت " & t.Get("duration") & " ثانیه"
	Next
	Return d
End Sub

#If JAVA
public static String localIps() throws Exception {
	StringBuilder sb = new StringBuilder();
	for (java.net.NetworkInterface ni : java.util.Collections.list(java.net.NetworkInterface.getNetworkInterfaces())) {
		String n = ni.getName();
		if (!ni.isUp() || ni.isLoopback() || n.matches("(rmnet|ccmni|tun|ppp|dummy|clat|v4-|pdp).*")) continue;
		for (java.net.InetAddress a : java.util.Collections.list(ni.getInetAddresses())) {
			if (a instanceof java.net.Inet4Address && a.isSiteLocalAddress()) {
				if (sb.length() > 0) sb.append(';');
				sb.append(a.getHostAddress());
			}
		}
	}
	return sb.toString();
}
#End If
