set shell := ["bash", "-euo", "pipefail", "-c"]

# List available recipes.
default:
    @just --list

# Format the Nix sources.
format:
    nix fmt

# Build the desktop client and create ./result.
build:
    nix build .#open-design

# Run the desktop client.
run:
    nix run .

# Build all checks for the native system.
check:
    nix flake check

# Evaluate every supported system without cross-building.
check-all:
    nix flake check --all-systems --no-build
