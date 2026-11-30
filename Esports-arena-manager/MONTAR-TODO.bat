@echo off
rem Instala lo necesario (Java 21, Node.js, PostgreSQL), compila y levanta todo el sistema.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0montar-todo.ps1" %*
