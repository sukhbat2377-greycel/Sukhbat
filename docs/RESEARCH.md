# The research behind Climb

Climb tries to make a high-altitude expedition feel the way it is described
by climbers and measured by physiologists. This page lists what the game
models, the numbers it uses, and where they come from. The tuning values live
in `src/shared/Config.lua`; the oxygen model is `src/shared/Physiology.lua`;
the body simulation is `src/server/BodyService.lua`.

## Scale

| | Real | Game |
| --- | --- | --- |
| Height | 3,400 m from Base Camp to the summit | 1,415 studs (2.4 m per stud) |
| Time | one day | 24 real minutes (one real second is one minute) |
| Base Camp | 5,150 m | y = 0 |
| Camps | C1 ~5,950 m, C2 ~6,500 m, C3 ~7,100 m, C4 ~7,950 m | built on platforms |
| Summit | 8,546 m | y ≈ 1,415 |

The route is modelled on the standard routes of the big Himalayan peaks:
moraine, icefall with crevasses and seracs, glacier basin, a steep ice face,
a yellow rock band, a high camp on a col, a long snow slope, a ridge, a rock
step and the summit.

## Oxygen

1. **Barometric pressure.** West's model atmosphere for the Himalaya:
   `PB = exp(6.63268 − 0.1112·h − 0.00149·h²)` mmHg, h in km. It gives
   253 mmHg on an 8,850 m summit, the value measured on Everest.
2. **Inspired oxygen.** `PiO2 = FiO2 · (PB − 47)`, where 47 mmHg is water
   vapour at body temperature.
3. **Bottled oxygen.** The flow (0.5–4 L/min) is diluted into the minute
   ventilation (15 L/min at rest up to ~100 L/min working) with a mask
   efficiency of 0.6, which raises FiO2. At 2 L/min on the summit this feels
   like about 7,500 m, matching climbers' reports that oxygen "takes off"
   around 1,000 m.
4. **Ventilation and acclimatization.** Hypoxia makes you breathe harder,
   which lowers arterial CO2 and raises alveolar O2. Acclimatization
   strengthens this response over days; exertion adds more. The game uses
   `PaCO2 = 40 − 29·d_acc^0.65 − 10·max(0, d_now − d_acc)` with
   `d = (100 − PiO2)/57`, and the alveolar gas equation
   `PAO2 = PiO2 − PaCO2/0.85`.
5. **Saturation.** Arterial PO2 is alveolar PO2 minus a gradient that widens
   with exertion and with pulmonary edema. The Severinghaus equation with a
   pH (Bohr) shift turns it into SpO2.
6. **Work capacity.** Capacity scales with saturation:
   `((SpO2 − 0.38)/0.59)^1.25`, then food, water, fatigue, illness and cold
   reduce it.

Checks of the model against published measurements:

| Situation | Game SpO2 | Real |
| --- | --- | --- |
| Sea level | 98% | 97–99% |
| 5,150 m, acclimatized | 85% | 80–88% at Everest Base Camp |
| 5,150 m, just arrived from 3,000 m | 63% | low 60s–70s on arrival |
| 8,400 m, acclimatized, no O2 | 61% at rest, 52% working | 54% mean (Grocott 2009) |
| 8,546 m, 2 L/min | 66% working | |
| 7,950 m asleep on 1 L/min | 88% | night oxygen at the high camp |

Work capacity at the summit without oxygen ends near 10–20% of sea level,
and about half at 5,800 m, as reported for Everest climbers.

## Acclimatization and altitude illness

- **Climb high, sleep low.** The body adapts during sleep, by up to
  400 m a night towards the height you slept at plus up to 700 m for the
  height you reached that day, capped at about 7,300 m (nobody acclimatizes
  fully above that).
- **Rate of ascent.** Sleeping more than 500 m above your acclimatized height
  in one night causes acute mountain sickness (WMS guideline: no more than
  500 m of sleeping height a day above 3,000 m, and a rest day every 1,000 m).
- **AMS, HACE, HAPE.** Severe AMS can turn into high-altitude cerebral edema
  (ataxia, confusion) or pulmonary edema (breathlessness at rest, wet cough),
  more often HAPE with hard work. Both get worse until you descend 300–1,000 m
  or breathe oxygen at 2 L/min or more. Dexamethasone (8 mg, then 4 mg every
  6 h) and nifedipine buy time but do not cure.
- **Deterioration.** Above about 6,500 m the body slowly wastes away: muscle
  loss, poor sleep, no appetite. Going back below 5,600 m reverses it. Above
  8,000 m the warnings come often: the death zone.

## Food and water

- Expedition energy use is 3,250–5,000 kcal a day, while climbers eat only
  50–70% of what they need because appetite fails at altitude. The game burns
  about 1.2 kcal a minute at rest plus up to 9 more working, and shivering
  adds more. Food eaten counts for less high up and with AMS.
- Dry cold air takes water with every breath; climbers need 4–5 L a day and
  400–800 mL an hour while working. Water only comes from melting snow on a
  stove (about 33 g of gas per litre), which takes time.

## Cold

- Air cools 6.5 °C per km of height (the standard lapse rate). Base Camp runs
  from about +2 °C in the day to −14 °C at night; weather lowers it further.
  Wind grows with height. A clear windless glacier basin at midday is a solar
  oven.
- **Wind chill** uses the NWS formula. Frostbite on bare skin takes about
  30, 10 and 5 minutes at wind chills of −28, −40 and −48 °C (NWS chart). A
  down suit, mitts and 8,000 m boots slow this a lot; working the jumar with
  thin gloves, hypoxia (less blood to fingers and toes), dehydration and
  hypothermia speed it up.
- **Core temperature** falls when the wind chill is below what your clothing
  handles (about −20 °C moving and −8 °C resting in standard kit, −50 / −34 °C
  in a summit suit). A tent adds about 18 °C, a sleeping bag 30 °C, a stove
  10 °C. Below 35 °C you are hypothermic; around 28 °C you die.

## Oxygen bottles and gear weights

- A 4 L composite bottle at 260–300 bar holds roughly 1,000–1,200 L of
  oxygen and weighs about 3.9 kg full. Reported durations at 2 L/min range
  from about 6.5 to 10 hours depending on bottle and regulator; the game uses
  1,200 L. Flows are 0.5–4 L/min; climbers sleep on 1 L/min at the high camp.
- Weights for tents, stoves, gas, food, ropes, screws, pickets, pitons and
  clothing follow typical expedition kit lists. Packs are capped at 28 kg.

## Sources

- J. B. West, "Prediction of barometric pressures at high altitude with the
  use of model atmospheres", *Journal of Applied Physiology*, 1996.
- American Alpine Journal, "Oxygenless climbs and barometric pressure"
  (summit pressure, work capacity on Everest).
- M. Grocott et al., "Arterial blood gases and oxygen content in climbers on
  Mount Everest", *New England Journal of Medicine*, 2009.
- J. W. Severinghaus, "Simple, accurate equations for human blood O2
  dissociation computations", *Journal of Applied Physiology*, 1979.
- Wilderness Medical Society clinical practice guidelines for acute altitude
  illness (Luks et al., 2019), summarised in *American Family Physician*,
  "High-Altitude Illness: Updated Prevention and Treatment Guidelines", 2020.
- "Nutrition at high altitude" review, *International Journal of
  Environmental Research and Public Health* 20(4):3186, 2023.
- US National Weather Service wind chill chart and formula.
- Wikipedia, "Bottled oxygen (climbing)": regulators, flows, bottle sizes.
