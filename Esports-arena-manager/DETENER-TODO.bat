@echo off
rem Apaga los microservicios, el API Gateway y el frontend.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0detener-todo.ps1"
