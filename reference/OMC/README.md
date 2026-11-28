# omc's reference results

Reference results for library versions that have none of their own (OpenModelica's library testing only
simulates them), made with omc: `<Name>_<version>/<key>.csv.xz`, one per experiment model omc simulated.
`reference_source` falls back to them (`omc_reference_dir`), so `coverage_target` gives these libraries
`references = true` and their runs go up to validate.

Made 2026-11-28 with omc 1.27.1 by `scripts/generate_omc_references.jl` (a Python version first):

- the experiment's start and stop time, tolerance min(the experiment's, 1e-8), 500 intervals, DASSL;
- the states (rSta in `<model>_init.xml`) the result keeps over time; without states, the algebraic variables
  (rAlg), at most 200; omc's `$` variables, protected, hideResult and constant ones are left out;
- no `comparisonSignals.txt`: the CSV's columns are the signals compared (`default_comparison_signals`).

| Library | Experiment models | References | Of the models OpenModelica's library testing v1.27 simulates |
|---|---|---|---|
| BusinessSimulation 2.2.0 | 13 | 8 | 8 of 12 |
| Chemical 2.0.0 | 74 | 43 | 38 of 39 |
| DeltaRobot 1.0.2 | 9 | 9 | 9 of 9 |
| HanserModelica 2.0.1 | 60 | 52 | 52 of 60 |
| ModelicaByExample 0.6.0 | 14 | 13 | 13 of 13 |
| OpenIPSL 3.1.0 | 182 | 156 | 155 of 160 |
| PNlib 3.0.0 | 92 | 92 | 92 of 92 |
| Pharmacolibrary 25.9.0 | 90 | 70 | 69 of 72 |
| PhotoVoltaics 2.1.0 | 16 | 16 | 16 of 16 |
| Physiolibrary 3.0.0 | 32 | 22 | 22 of 22 |
| PlanarMechanics 1.7.0 | 26 | 26 | 26 of 26 |
| StewartPlatform 1.0.2 | 11 | 11 | 11 of 11 |
| SystemDynamics 2.1.2 | 27 | 27 | 27 of 27 |
| ThermofluidStream 1.4.0 | 214 | 200 | 200 of 213 |
| VehicleInterfaces 2.0.2 | 11 | 11 | 11 of 11 |
| total | 871 | 756 | 749 of 783 |

Of the 34 models without a reference that the library testing simulates, 11 have only parameters (nothing to
compare) and 23 fail with omc 1.27.1 here (ThermofluidStream: the library testing uses 1.4.1 and omc 1.27.2).
Physiolibrary 3.0.0 needs Chemical 1.4.0 installed.

To add a library version: `julia --project=. scripts/generate_omc_references.jl <omc> <Name>_<version>`.
