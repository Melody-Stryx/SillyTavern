# SillyTavernAI - Local Windows Setup

This repository provides a one-click Windows installer for a local SillyTavern setup.

## Install

1. Download this repository using **Code → Download ZIP**, then extract it.
2. Double-click `Install-SillyTavernAI.bat`.
3. The installer places the application in `%USERPROFILE%\Desktop\SillyTavernAI`.
4. When installation finishes, double-click `Start-SillyTavernAI.bat` inside that folder.

The installer installs Git, Node.js LTS, Ollama, the Qwen3.5 9B model, and SillyTavern. It creates an Ollama model profile named `story-qwen` with story and character-fidelity instructions. It does not require `winget`: if Git or Node.js is missing, it downloads their official Windows installers directly.

## Connect the model

In SillyTavern, open **API Connections**, select **Text Completion → Ollama**, set the URL to `http://127.0.0.1:11434`, connect, and select `story-qwen`.

## Notes

- Windows 10/11 and an internet connection are required for installation and the initial model download.
- Inference runs locally after setup; there is no hosted API charge or daily message quota.
- An NVIDIA GPU is recommended. Model speed and context capacity depend on available GPU memory and system RAM.
- The model prompt is a baseline, not a guarantee of perfect canon portrayal. Character cards and lorebooks with accurate dialogue, relationships, timeline, and knowledge boundaries are important.
- The installer does not delete existing SillyTavern files. If its target SillyTavern folder already exists and is not a Git checkout, it stops rather than overwriting it.
