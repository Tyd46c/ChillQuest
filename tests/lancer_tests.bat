@echo off
rem Lance tous les tests de ChillQuest (hors du jeu). Resultat : "OK" si tout va bien.
cd /d "%~dp0.."
"%USERPROFILE%\Documents\ChillQuest Claude\venv-tests\Scripts\python.exe" -W ignore -m unittest discover -s tests -v
pause
