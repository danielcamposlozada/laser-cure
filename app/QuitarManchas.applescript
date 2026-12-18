-- Quitar Manchas Sony: arrastrá fotos ARW o carpetas sobre el ícono, o abrilo con doble clic.

on run
	set elegidos to choose folder with prompt "Elegí la carpeta con las fotos ARW (se revisan también las subcarpetas):" with multiple selections allowed
	procesar(elegidos)
end run

on open elegidos
	procesar(elegidos)
end open

on procesar(elegidos)
	set baseDir to (POSIX path of (path to home folder)) & "Library/Application Support/QuitarManchasSony"
	set py to quoted form of (baseDir & "/venv/bin/python")
	set rutas to ""
	repeat with e in elegidos
		set rutas to rutas & " " & quoted form of POSIX path of e
	end repeat
	set cmdBase to "cd " & quoted form of baseDir & " && " & py & " -m quitar_manchas.corregir "
	set lista to paragraphs of (do shell script cmdBase & "--listar" & rutas)
	if (count of lista) is 0 or (lista as text) is "" then
		display dialog "No encontré archivos ARW ahí." buttons {"OK"} default button 1 with icon caution
		return
	end if
	set total to count of lista
	set progress total steps to total
	set progress completed steps to 0
	set progress description to "Quitando manchas…"
	set nOk to 0
	set nYa to 0
	set nOtras to 0
	repeat with i from 1 to total
		set f to item i of lista
		set progress additional description to "Foto " & i & " de " & total
		set res to do shell script cmdBase & quoted form of f & " | grep -v RESUMEN || true"
		if res contains ": corregida" then
			set nOk to nOk + 1
		else if res contains "ya estaba" then
			set nYa to nYa + 1
		else
			set nOtras to nOtras + 1
		end if
		set progress completed steps to i
	end repeat
	set msg to "Listo ✅" & return & return & nOk & " fotos corregidas" & return & nYa & " ya estaban corregidas"
	if nOtras > 0 then set msg to msg & return & nOtras & " saltadas (otra cámara o archivo raro)"
	set msg to msg & return & return & "Los originales quedaron en la carpeta “Originales (con manchas)”."
	display dialog msg buttons {"OK"} default button 1
end procesar
