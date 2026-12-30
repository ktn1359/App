' Shared by B4A and B4i (B4XPages). Replace the code of B4XMainPage with this.
' B4A libraries: B4XPages, XUI, Network, JSON, JavaObject
' B4i libraries: B4XPages, iXUI, iNetwork, iJSON
Sub Class_Globals
	Private Root As B4XView
	Private xui As XUI
	Private UDP As UDPSocket
	Private Const DEVICE_PORT As Int = 4210
	Private Found As Map
	Private Expected As Int
	#If B4A
	Private txtCount, txtIp As EditText
	Private btnScan As Button
	Private lblStatus As Label
	Private lvDevices As ListView
	#Else
	Private txtCount, txtIp As TextField
	Private btnScan As Button
	Private lblStatus As Label
	Private txtList As TextView
	Private Server As ServerSocket
	#End If
End Sub

Public Sub Initialize
	Found.Initialize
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
	lvDevices.Initialize("")
	lvDevices.TwoLinesLayout.Label.TextColor = Colors.Black
	lvDevices.TwoLinesLayout.SecondLabel.TextColor = Colors.DarkGray
	#Else
	txtCount.HintText = "تعداد دستگاهها (اختیاری)"
	txtIp.HintText = "IP گوشی (خودکار)"
	btnScan.Initialize("btnScan", btnScan.STYLE_SYSTEM)
	lblStatus.Multiline = True
	txtList.Initialize("")
	txtList.Editable = False
	Server.Initialize(0, "Server")
	#End If
	btnScan.Text = "scan_new_device"
	Dim w As Int = Root.Width - 20dip
	Root.AddView(txtCount, 10dip, 10dip, w, 50dip)
	Root.AddView(txtIp, 10dip, 65dip, w, 50dip)
	Root.AddView(btnScan, 10dip, 120dip, w, 55dip)
	Root.AddView(lblStatus, 10dip, 180dip, w, 45dip)
	#If B4A
	Root.AddView(lvDevices, 0, 230dip, Root.Width, Root.Height - 230dip)
	#Else
	Root.AddView(txtList, 10dip, 230dip, w, Root.Height - 240dip)
	#End If
	UDP.Initialize("UDP", 0, 2048)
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

Private Sub btnScan_Click
	Dim ips As String = GetIps
	If ips.Contains(".") = False Then
		lblStatus.Text = "به WiFi وصل شوید یا Hotspot را روشن کنید"
		Return
	End If
	btnScan.Enabled = False
	Found.Initialize
	#If B4A
	lvDevices.Clear
	#Else
	txtList.Text = ""
	#End If
	Expected = 0
	If IsNumber(txtCount.Text) Then Expected = txtCount.Text
	lblStatus.Text = "اسکن: " & ips.Replace(";", "  ")
	Dim data() As Byte = "DISCOVER".GetBytes("UTF8")
	For attempt = 1 To 4
		For Each ip As String In Regex.Split(";", ips)
			Dim prefix As String = ip.SubString2(0, ip.LastIndexOf(".") + 1)
			For i = 1 To 254
				If Done Then Exit
				If prefix & i <> ip Then
					Dim p As UDPPacket
					p.Initialize(data, prefix & i, DEVICE_PORT)
					UDP.Send(p)
					Sleep(8)
				End If
			Next
		Next
		If Done Then Exit
		Sleep(700)
	Next
	btnScan.Enabled = True
	lblStatus.Text = "پایان: " & Found.Size & " دستگاه پیدا شد"
End Sub

Private Sub Done As Boolean
	Return Expected > 0 And Found.Size >= Expected
End Sub

Private Sub UDP_PacketArrived (Packet As UDPPacket)
	Try
		Dim jp As JSONParser
		jp.Initialize(BytesToString(Packet.Data, Packet.Offset, Packet.Length, "UTF8"))
		Dim m As Map = jp.NextObject
		Dim mac As String = m.Get("mac")
		If mac = "null" Or Found.ContainsKey(mac) Or Done Then Return
		Found.Put(mac, m)
		#If B4A
		lvDevices.AddTwoLines(m.Get("device") & "   " & m.Get("ip"), "MAC: " & mac)
		#Else
		txtList.Text = txtList.Text & m.Get("device") & "  " & m.Get("ip") & CRLF & "MAC: " & mac & CRLF & CRLF
		#End If
	Catch
		Log(LastException)
	End Try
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
