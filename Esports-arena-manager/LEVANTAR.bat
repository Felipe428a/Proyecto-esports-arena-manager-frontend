@echo off
rem Levanta el sistema ya instalado (no instala ni compila nada; no necesita internet).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0montar-todo.ps1" -SoloLevantar %*
