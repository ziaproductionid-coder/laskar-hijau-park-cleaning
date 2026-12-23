# Godot 3D Character Controller Reference

Reference repository: https://github.com/friendlycosmonaut/basic-3d-character-controller
License: MIT (copyright notice must be retained if code is copied).

## Inspection result

The reference is a genuine Godot project. Its useful parts are:
- Third-person CharacterBody3D movement with acceleration/deceleration.
- A separate camera rig using SpringArm3D to reduce camera clipping.
- Animation state transitions for idle, jog, sprint, jump and roll.

## Compatibility notes for Laskar Hijau

Do not replace the current main scene wholesale:
- The reference player script expects its own input actions (left/right/up/down, run, jump, roll).
- It expects a specific Godotnaut model and exact animation names (Idle, Jog_Fwd, Sprint, Jump_* and Roll).
- Laskar Hijau already has a different Arjun GLB, custom touch joystick, camera-drag input, tool selection, task interactions and portrait layout.
- Copying the reference player scene as-is would break those existing integrations.

## Safe adaptation plan

1. Keep Laskar Hijau's Arjun model and existing touch controls.
2. Adapt the reference's acceleration/deceleration and camera spring-arm ideas in a separate prototype.
3. Map the prototype to the existing mobile joystick and touch-camera input rather than introducing keyboard-only controls.
4. Validate animation names against Arjun's actual AnimationPlayer before enabling transitions.
5. Keep the current main scene intact until the prototype passes web and Android builds and can be tested on a phone.

This file records the inspected reference and integration constraints. It does not activate or replace any gameplay code.
