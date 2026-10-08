---
name: physics-validation
description: Validate VirtualLab DC electrical models and solver changes against SI units, analytical circuit results, conservation, and invalid or non-unique circuits. Use for Electricity calculation work; visual equipment changes alone do not require this workflow.
---

# VirtualLab physics validation

Read `docs/ELECTRICITY.md` for terminal conventions, numeric domain and solver diagnostics. Keep solver tests independent of Node3D and scene-tree state. Do not expand the user's authorized phase to wiring UI or persistence.

- Use V, A, Ω, W internally. Voltage and branch current are positive from the model's first terminal to its second. A supplying voltage source normally has negative current and power; never take absolute values to hide meter reversal.
- Choose expected results independently of the solver: Ohm's law, equivalent resistance, Kirchhoff laws and power balance. Balanced bridge and loaded four-terminal rheostat cases prevent template-based implementations from passing.
- Treat a reference potential per disconnected island as a gauge choice, not a physical earth connection. Voltage between islands is unknown. Do not add hidden grounding or small resistances just to make a singular matrix invertible.
- Four-terminal rheostat: lower-end resistances are R*x and R*(1-x), upper rail posts are one conductor. Test both lower ends, each lower/upper pair, both upper posts, all four posts with a load, and exact endpoints x=0/1.
- Test ideal short, contradictory constraints and redundant constraints separately. Keep determined quantities, report undetermined quantities as null, and never substitute zero or Infinity for an unknown measurement.
- Compare numeric results with an explicit tolerance; also check KCL and signed total power. Exercise non-finite/invalid parameters, deletion cleanup and recomputation after state changes.
- Run `python3 tools/verify.py --godot <Godot-4.7.2 executable>`. Inspect logs for engine errors/warnings and actual GUT assertions. Run a clean checkout without `.godot` when newly registering classes or changing module loading.
- Report test counts and physical limits actually verified. Automated solver tests do not certify native mouse interaction, Windows performance, bulb temperature models or transient response.
