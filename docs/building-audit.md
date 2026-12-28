# Building audit

Written by `tools/audit_buildings.py`. Do not edit by hand.

What can be checked from open data, for all 417 buildings, and what cannot.

| Property | Checked against real data | Not checked (generated or assumed) |
|---|---|---|
| Footprint and size | 386 agree with the laser surface model | 31 disagree, 0 too small to test |
| Height | 393 measured ridge | 24 default by type |
| Roof shape and pitch | 314 fitted to the surface model | 103 generated gable or flat |
| Volumes | 178 buildings are cut into 460 volumes with a roof each (footprint shape and surface model) | 239 are one volume |
| Roof on every volume | 316 buildings have a fitted roof on every volume | 101 have at least one volume with a generated roof |
| Wall colour | 77 read from road photos | 340 generated |
| Windows, doors, details | 30 buildings with at least one photographed wall (54 walls) | 387 buildings fully generated |

Road photos (Statens vegvesen, Vegbilder) exist only along Fv281. Buildings that
cannot be seen from Fv281 have no open image source, so their colour, windows,
doors and details cannot be checked and stay generated.

## Footprints that disagree with the surface model

Share of the footprint standing at least 1.8 m over the ground. Low values mean
the mapped footprint is probably wrong or the building is gone.

| Building | Type | Area m2 | Share over 1.8 m |
|---|---|---|---|
| b058 | outbuilding | 7 | 0 % |
| b060 | religious | 8 | 0 % |
| b066 | outbuilding | 4 | 0 % |
| b069 | outbuilding | 4 | 0 % |
| b071 | outbuilding | 8 | 0 % |
| b105 | outbuilding | 49 | 0 % |
| b177 | outbuilding | 26 | 0 % |
| b237 | outbuilding | 17 | 0 % |
| b247 | outbuilding | 56 | 0 % |
| b249 | outbuilding | 30 | 0 % |
| b290 | outbuilding | 44 | 0 % |
| b321 | outbuilding | 58 | 0 % |
| b129 | outbuilding | 31 | 5 % |
| b347 | outbuilding | 64 | 9 % |
| b363 | outbuilding | 61 | 9 % |
| b274 | outbuilding | 45 | 10 % |
| b184 | outbuilding | 97 | 10 % |
| b366 | outbuilding | 69 | 16 % |
| b073 | outbuilding | 11 | 17 % |
| b017 | outbuilding | 25 | 20 % |
| b243 | outbuilding | 58 | 20 % |
| b003 | outbuilding | 9 | 25 % |
| b053 | outbuilding | 13 | 25 % |
| b336 | house | 171 | 28 % |
| b021 | outbuilding | 82 | 37 % |
| b285 | house | 87 | 40 % |
| b065 | outbuilding | 16 | 50 % |
| b075 | outbuilding | 9 | 50 % |
| b038 | outbuilding | 66 | 58 % |
| b027 | outbuilding | 53 | 58 % |
| b106 | house | 136 | 59 % |

## All buildings

| Building | Type | Area m2 | Size check | Ridge m | Roof | Volumes | Colour | Photo walls |
|---|---|---|---|---|---|---|---|---|
| b001 | industrial | 1338 | 100 % | 12.7 | generated | 5 | generated | 0 of 12 |
| b002 | outbuilding | 14 | 100 % | 4.2 | flat 0° | 1 | generated | 0 of 4 |
| b003 | outbuilding | 9 | 25 % | default | generated | 1 | generated | 0 of 4 |
| b004 | outbuilding | 26 | 88 % | 3.1 | hip 49° | 1 | generated | 0 of 4 |
| b005 | terrace | 88 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b006 | terrace | 81 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b007 | terrace | 82 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b008 | terrace | 78 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b009 | terrace | 79 | 100 % | 4.7 | gable 21° | 1 | generated | 0 of 4 |
| b010 | terrace | 82 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b011 | terrace | 73 | 100 % | 4.9 | gable 22° | 1 | generated | 0 of 4 |
| b012 | terrace | 74 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b013 | house | 184 | 100 % | 6.6 | generated | 3 (not all fitted) | photo | 0 of 7 |
| b014 | terrace | 88 | 100 % | 7.2 | generated | 2 | generated | 0 of 5 |
| b015 | terrace | 130 | 100 % | 8.9 | gable 38° | 1 | photo | 1 of 4 |
| b016 | house | 169 | 100 % | 6.5 | gable 17° | 4 | photo | 0 of 7 |
| b017 | outbuilding | 25 | 20 % | default | generated | 1 | generated | 0 of 5 |
| b018 | outbuilding | 63 | 98 % | 3.5 | gable 18° | 1 | generated | 0 of 4 |
| b019 | outbuilding | 54 | 95 % | 3.1 | flat 0° | 1 | generated | 0 of 4 |
| b020 | outbuilding | 39 | 100 % | 3.0 | gable 15° | 1 | generated | 0 of 4 |
| b021 | outbuilding | 82 | 37 % | 2.8 | shed 25° | 2 | generated | 0 of 4 |
| b022 | outbuilding | 45 | 100 % | 3.3 | flat 0° | 1 | generated | 0 of 4 |
| b023 | house | 117 | 99 % | 5.7 | gable 23° | 1 | generated | 0 of 4 |
| b024 | outbuilding | 48 | 86 % | 3.6 | gable 20° | 1 | generated | 0 of 5 |
| b025 | outbuilding | 19 | 73 % | 2.3 | flat 0° | 1 | photo | 0 of 4 |
| b026 | outbuilding | 58 | 100 % | 3.8 | flat 0° | 1 | generated | 0 of 4 |
| b027 | outbuilding | 53 | 58 % | 3.0 | gable 20° | 1 | generated | 0 of 4 |
| b028 | outbuilding | 14 | 100 % | 7.3 | shed 55° | 1 | generated | 0 of 4 |
| b029 | outbuilding | 51 | 100 % | 4.5 | gable 33° | 1 | generated | 0 of 4 |
| b030 | outbuilding | 35 | 100 % | 3.4 | gable 25° | 1 | generated | 0 of 4 |
| b031 | outbuilding | 23 | 100 % | 2.3 | flat 0° | 1 | generated | 0 of 4 |
| b032 | outbuilding | 23 | 100 % | 3.0 | shed 10° | 1 | generated | 0 of 4 |
| b033 | outbuilding | 34 | 87 % | 2.9 | hip 28° | 1 | generated | 0 of 4 |
| b034 | outbuilding | 14 | 88 % | 6.4 | shed 50° | 1 | generated | 0 of 2 |
| b035 | outbuilding | 49 | 100 % | 4.7 | shed 14° | 1 | generated | 0 of 4 |
| b036 | outbuilding | 24 | 94 % | 4.2 | shed 24° | 1 | generated | 0 of 3 |
| b037 | outbuilding | 73 | 90 % | 3.8 | hip 38° | 1 | generated | 0 of 4 |
| b038 | outbuilding | 66 | 58 % | 3.6 | hip 44° | 1 | generated | 0 of 4 |
| b039 | outbuilding | 23 | 77 % | 2.5 | gable 8° | 1 | generated | 0 of 4 |
| b040 | outbuilding | 39 | 100 % | 3.2 | gable 20° | 1 | generated | 0 of 4 |
| b041 | outbuilding | 63 | 100 % | 5.7 | gable 21° | 1 | photo | 0 of 4 |
| b042 | terrace | 83 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b043 | outbuilding | 20 | 86 % | 2.5 | flat 0° | 1 | generated | 0 of 4 |
| b044 | outbuilding | 32 | 91 % | 2.3 | flat 0° | 1 | generated | 0 of 4 |
| b045 | outbuilding | 16 | 100 % | 6.2 | gable 26° | 1 | generated | 0 of 4 |
| b046 | outbuilding | 14 | 86 % | 2.3 | flat 0° | 1 | generated | 0 of 2 |
| b047 | house | 102 | 100 % | 7.3 | gable 39° | 2 | generated | 0 of 5 |
| b048 | outbuilding | 52 | 100 % | 3.3 | gable 22° | 1 | generated | 0 of 4 |
| b049 | outbuilding | 28 | 100 % | 3.5 | gable 16° | 1 | generated | 0 of 4 |
| b050 | outbuilding | 15 | 89 % | 4.6 | gable 25° | 1 | generated | 0 of 4 |
| b051 | outbuilding | 16 | 78 % | 3.5 | flat 0° | 1 | generated | 0 of 4 |
| b052 | outbuilding | 28 | 100 % | 2.7 | gable 18° | 1 | generated | 0 of 4 |
| b053 | outbuilding | 13 | 25 % | default | generated | 1 | generated | 0 of 2 |
| b054 | outbuilding | 13 | 67 % | default | generated | 1 | generated | 0 of 2 |
| b055 | outbuilding | 54 | 100 % | 5.2 | gable 35° | 1 | generated | 0 of 4 |
| b056 | civic | 35 | 96 % | 3.3 | gable 23° | 1 | generated | 0 of 4 |
| b057 | industrial | 23 | 100 % | 3.1 | flat 0° | 1 | generated | 0 of 4 |
| b058 | outbuilding | 7 | 0 % | default | generated | 1 | generated | 0 of 1 |
| b059 | religious | 6 | 100 % | 6.2 | generated | 1 | generated | 0 of 0 |
| b060 | religious | 8 | 0 % | default | generated | 1 | generated | 0 of 2 |
| b061 | outbuilding | 82 | 96 % | 3.8 | gable 18° | 1 | photo | 0 of 4 |
| b062 | outbuilding | 52 | 90 % | 3.0 | gable 18° | 1 | generated | 0 of 4 |
| b063 | outbuilding | 16 | 100 % | 3.1 | hip 26° | 1 | generated | 0 of 0 |
| b064 | outbuilding | 11 | 100 % | 2.4 | hip 26° | 1 | generated | 0 of 2 |
| b065 | outbuilding | 16 | 50 % | 2.2 | flat 0° | 1 | generated | 0 of 2 |
| b066 | outbuilding | 4 | 0 % | default | generated | 1 | generated | 0 of 0 |
| b067 | outbuilding | 30 | 60 % | 2.3 | flat 0° | 1 | generated | 0 of 4 |
| b068 | outbuilding | 14 | 100 % | 2.9 | gable 27° | 1 | generated | 0 of 2 |
| b069 | outbuilding | 4 | 0 % | default | generated | 1 | generated | 0 of 0 |
| b070 | outbuilding | 60 | 71 % | 2.9 | shed 17° | 2 | generated | 0 of 5 |
| b071 | outbuilding | 8 | 0 % | default | generated | 1 | generated | 0 of 2 |
| b072 | outbuilding | 23 | 100 % | 2.4 | flat 0° | 1 | generated | 0 of 4 |
| b073 | outbuilding | 11 | 17 % | default | generated | 1 | generated | 0 of 4 |
| b074 | outbuilding | 64 | 90 % | 3.6 | hip 31° | 1 | generated | 0 of 4 |
| b075 | outbuilding | 9 | 50 % | 2.2 | generated | 1 | generated | 0 of 2 |
| b076 | house | 134 | 99 % | 7.1 | gable 45° | 2 | generated | 0 of 5 |
| b077 | house | 156 | 98 % | 5.0 | generated | 2 | photo | 0 of 7 |
| b078 | outbuilding | 11 | 100 % | 3.2 | shed 17° | 1 | generated | 0 of 4 |
| b079 | outbuilding | 15 | 100 % | 4.3 | gable 19° | 1 | generated | 0 of 4 |
| b080 | outbuilding | 22 | 100 % | 2.5 | gable 18° | 1 | photo | 0 of 4 |
| b081 | retail | 78 | 87 % | 3.1 | gable 10° | 1 | photo | 0 of 4 |
| b082 | house | 125 | 100 % | 7.5 | gable 22° | 2 | generated | 0 of 5 |
| b083 | house | 202 | 99 % | 9.0 | hip 49° | 3 (not all fitted) | generated | 0 of 6 |
| b084 | house | 116 | 100 % | 8.1 | generated | 4 | generated | 0 of 9 |
| b085 | house | 99 | 100 % | 8.1 | gable 30° | 1 | generated | 0 of 4 |
| b086 | outbuilding | 50 | 100 % | 3.3 | flat 0° | 2 (not all fitted) | generated | 0 of 5 |
| b087 | outbuilding | 41 | 100 % | 4.5 | gable 48° | 1 | generated | 0 of 4 |
| b088 | outbuilding | 27 | 100 % | 4.4 | shed 14° | 1 | generated | 0 of 4 |
| b089 | house | 154 | 84 % | 7.8 | gable 29° | 2 | photo | 1 of 6 |
| b090 | outbuilding | 52 | 100 % | 3.7 | gable 22° | 1 | photo | 0 of 4 |
| b091 | religious | 232 | 100 % | 7.3 | gable 17° | 3 | photo | 0 of 6 |
| b092 | outbuilding | 70 | 100 % | 4.1 | gable 21° | 1 | photo | 0 of 4 |
| b093 | house | 220 | 98 % | 6.0 | generated | 2 | photo | 0 of 6 |
| b094 | house | 219 | 100 % | 8.6 | generated | 3 | photo | 2 of 9 |
| b095 | house | 227 | 100 % | 9.1 | generated | 3 | generated | 0 of 7 |
| b096 | civic | 370 | 100 % | 8.6 | flat 0° | 1 | photo | 1 of 4 |
| b097 | house | 204 | 100 % | 9.5 | generated | 2 (not all fitted) | photo | 2 of 7 |
| b098 | house | 114 | 100 % | 5.3 | gable 21° | 2 (not all fitted) | generated | 0 of 5 |
| b099 | apartments | 325 | 100 % | 13.6 | generated | 2 (not all fitted) | photo | 4 of 5 |
| b100 | house | 90 | 100 % | 5.0 | gable 18° | 2 | generated | 0 of 5 |
| b101 | house | 38 | 96 % | 4.1 | shed 12° | 1 | generated | 0 of 4 |
| b102 | outbuilding | 82 | 100 % | 4.8 | gable 15° | 1 | generated | 0 of 4 |
| b103 | house | 79 | 100 % | 7.9 | generated | 1 | generated | 0 of 4 |
| b104 | house | 143 | 100 % | 4.9 | gable 21° | 2 | generated | 0 of 7 |
| b105 | outbuilding | 49 | 0 % | default | generated | 1 | generated | 0 of 4 |
| b106 | house | 136 | 59 % | 5.6 | generated | 4 | generated | 0 of 7 |
| b107 | house | 123 | 100 % | 6.6 | gable 28° | 2 | generated | 0 of 8 |
| b108 | house | 193 | 100 % | 5.0 | gable 18° | 3 (not all fitted) | generated | 0 of 7 |
| b109 | outbuilding | 48 | 100 % | 3.4 | gable 16° | 1 | generated | 0 of 4 |
| b110 | house | 111 | 100 % | 6.8 | gable 23° | 3 (not all fitted) | generated | 0 of 5 |
| b111 | outbuilding | 58 | 100 % | 3.9 | gable 20° | 1 | generated | 0 of 4 |
| b112 | outbuilding | 191 | 100 % | 5.4 | generated | 2 | generated | 0 of 7 |
| b113 | outbuilding | 15 | 89 % | default | generated | 1 | generated | 0 of 2 |
| b114 | house | 103 | 100 % | 8.2 | generated | 2 (not all fitted) | generated | 0 of 6 |
| b115 | house | 138 | 100 % | 7.5 | gable 24° | 3 | generated | 0 of 8 |
| b116 | outbuilding | 23 | 100 % | 2.8 | gable 18° | 1 | generated | 0 of 4 |
| b117 | outbuilding | 23 | 93 % | 2.6 | flat 0° | 1 | generated | 0 of 4 |
| b118 | house | 259 | 89 % | 7.4 | generated | 6 (not all fitted) | generated | 0 of 14 |
| b119 | house | 88 | 100 % | 7.9 | gable 40° | 2 (not all fitted) | generated | 0 of 5 |
| b120 | house | 114 | 100 % | 7.5 | gable 26° | 1 | generated | 0 of 4 |
| b121 | outbuilding | 90 | 90 % | 3.7 | hip 28° | 2 | generated | 0 of 5 |
| b122 | outbuilding | 52 | 90 % | 4.0 | shed 16° | 1 | generated | 0 of 5 |
| b123 | house | 151 | 100 % | 7.4 | generated | 2 (not all fitted) | generated | 0 of 5 |
| b124 | house | 116 | 100 % | 6.1 | gable 23° | 1 | generated | 0 of 4 |
| b125 | outbuilding | 35 | 100 % | 4.3 | shed 30° | 1 | generated | 0 of 4 |
| b126 | house | 131 | 100 % | 7.9 | generated | 2 (not all fitted) | generated | 0 of 7 |
| b127 | house | 104 | 80 % | 7.1 | hip 55° | 3 | generated | 0 of 6 |
| b128 | outbuilding | 46 | 100 % | 4.8 | gable 32° | 1 | generated | 0 of 4 |
| b129 | outbuilding | 31 | 5 % | default | generated | 1 | generated | 0 of 4 |
| b130 | terrace | 74 | 100 % | 4.7 | gable 22° | 1 | generated | 0 of 4 |
| b131 | school | 1257 | 100 % | 13.8 | generated | 1 | generated | 0 of 18 |
| b132 | outbuilding | 97 | 77 % | 3.8 | generated | 3 | generated | 0 of 8 |
| b133 | house | 219 | 100 % | 6.2 | gable 10° | 1 | photo | 0 of 4 |
| b134 | house | 80 | 84 % | 7.9 | generated | 1 | generated | 0 of 5 |
| b135 | house | 160 | 100 % | 8.2 | gable 26° | 3 | generated | 0 of 9 |
| b136 | house | 120 | 100 % | 8.7 | gable 31° | 2 | generated | 0 of 6 |
| b137 | outbuilding | 23 | 100 % | 4.0 | shed 36° | 1 | generated | 0 of 4 |
| b138 | outbuilding | 22 | 100 % | 2.8 | gable 21° | 1 | generated | 0 of 4 |
| b139 | house | 141 | 100 % | 4.7 | hip 13° | 2 | generated | 0 of 6 |
| b140 | outbuilding | 43 | 94 % | 3.4 | gable 29° | 1 | generated | 0 of 4 |
| b141 | house | 109 | 87 % | 6.5 | hip 42° | 3 (not all fitted) | generated | 0 of 8 |
| b142 | outbuilding | 54 | 100 % | 3.6 | gable 34° | 1 | generated | 0 of 5 |
| b143 | house | 108 | 98 % | 7.7 | gable 37° | 3 | generated | 0 of 6 |
| b144 | house | 108 | 100 % | 8.2 | gable 40° | 3 (not all fitted) | generated | 0 of 7 |
| b145 | outbuilding | 108 | 100 % | 4.9 | gable 25° | 1 | generated | 0 of 4 |
| b146 | house | 134 | 100 % | 8.1 | generated | 2 | generated | 0 of 7 |
| b147 | house | 127 | 99 % | 5.4 | gable 22° | 2 | generated | 0 of 6 |
| b148 | outbuilding | 22 | 100 % | 2.5 | flat 0° | 1 | generated | 0 of 4 |
| b149 | house | 146 | 100 % | 5.7 | gable 14° | 3 | generated | 0 of 5 |
| b150 | house | 109 | 100 % | 6.4 | gable 12° | 1 | generated | 0 of 5 |
| b151 | house | 163 | 100 % | 6.3 | gable 16° | 3 | generated | 0 of 10 |
| b152 | outbuilding | 32 | 78 % | 3.7 | hip 48° | 1 | generated | 0 of 4 |
| b153 | house | 99 | 100 % | 8.7 | hip 21° | 2 (not all fitted) | generated | 0 of 6 |
| b154 | house | 130 | 100 % | 5.8 | gable 21° | 1 | generated | 0 of 4 |
| b155 | outbuilding | 25 | 100 % | 2.5 | hip 12° | 1 | generated | 0 of 4 |
| b156 | outbuilding | 33 | 65 % | 2.9 | shed 23° | 1 | generated | 0 of 5 |
| b157 | house | 145 | 99 % | 7.2 | gable 34° | 4 (not all fitted) | generated | 0 of 8 |
| b158 | house | 143 | 100 % | 7.4 | generated | 3 (not all fitted) | generated | 0 of 9 |
| b159 | outbuilding | 49 | 97 % | 3.6 | gable 25° | 1 | generated | 0 of 4 |
| b160 | house | 230 | 100 % | 6.0 | gable 17° | 4 (not all fitted) | generated | 0 of 8 |
| b161 | retail | 320 | 98 % | 4.6 | gable 11° | 5 | photo | 0 of 9 |
| b162 | house | 132 | 100 % | 8.1 | gable 24° | 3 | generated | 0 of 6 |
| b163 | house | 128 | 100 % | 6.9 | generated | 2 (not all fitted) | generated | 0 of 4 |
| b164 | outbuilding | 47 | 100 % | 3.6 | gable 16° | 1 | generated | 0 of 4 |
| b165 | outbuilding | 27 | 100 % | 2.9 | gable 26° | 1 | generated | 0 of 4 |
| b166 | outbuilding | 56 | 100 % | 3.7 | gable 21° | 1 | generated | 0 of 4 |
| b167 | house | 183 | 93 % | 5.5 | gable 29° | 2 | generated | 0 of 6 |
| b168 | outbuilding | 80 | 68 % | 3.1 | shed 12° | 3 | photo | 0 of 6 |
| b169 | house | 118 | 100 % | 6.2 | hip 13° | 2 (not all fitted) | photo | 0 of 6 |
| b170 | house | 145 | 100 % | 6.5 | gable 21° | 4 | photo | 0 of 8 |
| b171 | outbuilding | 57 | 100 % | 3.5 | gable 7° | 1 | generated | 0 of 5 |
| b172 | house | 135 | 100 % | 6.7 | gable 22° | 1 | photo | 0 of 4 |
| b173 | house | 105 | 100 % | 7.3 | gable 31° | 2 | generated | 0 of 6 |
| b174 | house | 200 | 98 % | 6.2 | generated | 3 (not all fitted) | photo | 0 of 6 |
| b175 | outbuilding | 29 | 100 % | 3.3 | gable 22° | 1 | photo | 0 of 4 |
| b176 | outbuilding | 24 | 100 % | 2.3 | gable 13° | 1 | generated | 0 of 4 |
| b177 | outbuilding | 26 | 0 % | default | generated | 1 | generated | 0 of 4 |
| b178 | house | 103 | 100 % | 7.1 | generated | 2 | photo | 2 of 4 |
| b179 | outbuilding | 89 | 100 % | 3.5 | gable 18° | 1 | photo | 0 of 4 |
| b180 | retail | 67 | 100 % | 3.8 | gable 19° | 1 | photo | 1 of 4 |
| b181 | house | 153 | 100 % | 7.7 | gable 40° | 3 | generated | 0 of 5 |
| b182 | house | 185 | 100 % | 4.9 | gable 18° | 2 | generated | 0 of 6 |
| b183 | outbuilding | 27 | 100 % | 4.9 | gable 32° | 1 | generated | 0 of 4 |
| b184 | outbuilding | 97 | 10 % | default | generated | 1 | generated | 0 of 4 |
| b185 | house | 120 | 100 % | 8.3 | gable 42° | 4 | generated | 0 of 7 |
| b186 | house | 189 | 96 % | 5.0 | gable 31° | 1 | generated | 0 of 4 |
| b187 | house | 130 | 100 % | 4.8 | gable 19° | 1 | generated | 0 of 5 |
| b188 | retail | 775 | 99 % | 7.5 | flat 0° | 5 (not all fitted) | photo | 0 of 12 |
| b189 | house | 635 | 100 % | 7.0 | generated | 4 (not all fitted) | photo | 4 of 9 |
| b190 | house | 182 | 94 % | 5.7 | hip 37° | 3 | generated | 0 of 7 |
| b191 | house | 187 | 96 % | 6.1 | shed 19° | 2 | generated | 0 of 5 |
| b192 | religious | 430 | 100 % | 6.8 | generated | 2 | photo | 1 of 7 |
| b193 | house | 139 | 100 % | 9.2 | gable 31° | 2 | photo | 0 of 7 |
| b194 | retail | 326 | 100 % | 7.3 | shed 8° | 4 | photo | 2 of 6 |
| b195 | house | 152 | 100 % | 7.5 | gable 34° | 1 | generated | 0 of 5 |
| b196 | office | 295 | 100 % | 10.4 | generated | 3 (not all fitted) | photo | 2 of 7 |
| b197 | house | 94 | 100 % | 7.0 | generated | 2 (not all fitted) | generated | 0 of 7 |
| b198 | retail | 175 | 100 % | 9.5 | gable 37° | 1 | photo | 3 of 4 |
| b199 | outbuilding | 59 | 100 % | 3.8 | gable 29° | 1 | generated | 0 of 4 |
| b200 | outbuilding | 13 | 75 % | 2.4 | hip 26° | 1 | photo | 0 of 4 |
| b201 | house | 133 | 100 % | 7.2 | gable 32° | 2 | generated | 0 of 4 |
| b202 | house | 89 | 100 % | 7.6 | gable 31° | 1 | photo | 2 of 5 |
| b203 | outbuilding | 86 | 100 % | 5.3 | generated | 2 (not all fitted) | photo | 0 of 6 |
| b204 | house | 128 | 100 % | 8.6 | gable 27° | 1 | generated | 0 of 4 |
| b205 | outbuilding | 66 | 100 % | 3.7 | gable 28° | 1 | generated | 0 of 4 |
| b206 | house | 94 | 100 % | 6.4 | gable 35° | 2 | photo | 0 of 4 |
| b207 | house | 144 | 100 % | 7.9 | generated | 2 (not all fitted) | generated | 0 of 8 |
| b208 | outbuilding | 17 | 100 % | 3.5 | gable 36° | 1 | generated | 0 of 4 |
| b209 | house | 148 | 100 % | 7.8 | gable 36° | 4 | generated | 0 of 9 |
| b210 | outbuilding | 48 | 100 % | 12.4 | generated | 2 | generated | 0 of 4 |
| b211 | house | 91 | 100 % | 8.1 | gable 46° | 3 (not all fitted) | generated | 0 of 5 |
| b212 | house | 126 | 92 % | 8.2 | generated | 2 | generated | 0 of 4 |
| b213 | house | 94 | 100 % | 7.5 | gable 34° | 1 | photo | 1 of 4 |
| b214 | house | 143 | 96 % | 7.4 | generated | 3 | photo | 0 of 7 |
| b215 | outbuilding | 25 | 75 % | 2.3 | gable 25° | 1 | generated | 0 of 4 |
| b216 | house | 135 | 100 % | 5.0 | gable 18° | 1 | generated | 0 of 6 |
| b217 | house | 119 | 100 % | 7.2 | gable 33° | 3 | generated | 0 of 4 |
| b218 | outbuilding | 57 | 98 % | 4.6 | flat 0° | 1 | generated | 0 of 5 |
| b219 | house | 114 | 100 % | 6.5 | gable 35° | 1 | generated | 0 of 6 |
| b220 | outbuilding | 57 | 100 % | 3.3 | flat 0° | 2 | generated | 0 of 8 |
| b221 | house | 82 | 100 % | 5.9 | hip 23° | 2 | photo | 0 of 3 |
| b222 | house | 111 | 100 % | 8.8 | generated | 2 | generated | 0 of 4 |
| b223 | outbuilding | 21 | 100 % | 3.6 | gable 34° | 1 | generated | 0 of 4 |
| b224 | outbuilding | 30 | 100 % | 3.2 | gable 21° | 1 | generated | 0 of 4 |
| b225 | house | 152 | 92 % | 7.1 | hip 42° | 2 | generated | 0 of 7 |
| b226 | outbuilding | 32 | 100 % | 3.8 | gable 33° | 1 | generated | 0 of 4 |
| b227 | house | 171 | 100 % | 7.6 | generated | 2 (not all fitted) | generated | 0 of 8 |
| b228 | house | 159 | 100 % | 8.7 | gable 25° | 1 | generated | 0 of 4 |
| b229 | house | 190 | 100 % | 7.4 | hip 31° | 2 | generated | 0 of 6 |
| b230 | house | 89 | 100 % | 5.9 | gable 16° | 3 | generated | 0 of 6 |
| b231 | house | 129 | 100 % | 7.8 | generated | 3 | photo | 0 of 5 |
| b232 | house | 112 | 100 % | 8.6 | gable 42° | 3 (not all fitted) | generated | 0 of 4 |
| b233 | house | 84 | 100 % | 9.0 | generated | 2 (not all fitted) | photo | 1 of 6 |
| b234 | house | 94 | 100 % | 9.6 | generated | 2 | photo | 2 of 6 |
| b235 | outbuilding | 81 | 98 % | 4.6 | gable 25° | 1 | generated | 0 of 4 |
| b236 | house | 71 | 100 % | 5.0 | gable 38° | 1 | photo | 0 of 4 |
| b237 | outbuilding | 17 | 0 % | default | generated | 1 | generated | 0 of 2 |
| b238 | house | 131 | 100 % | 7.4 | shed 16° | 2 | photo | 1 of 7 |
| b239 | outbuilding | 22 | 100 % | 13.5 | shed 55° | 1 | generated | 0 of 4 |
| b240 | house | 75 | 92 % | 8.2 | generated | 2 (not all fitted) | photo | 2 of 5 |
| b241 | house | 96 | 100 % | 7.1 | gable 27° | 1 | photo | 1 of 4 |
| b242 | outbuilding | 46 | 100 % | 3.1 | gable 29° | 2 (not all fitted) | generated | 0 of 5 |
| b243 | outbuilding | 58 | 20 % | 2.5 | generated | 2 (not all fitted) | generated | 0 of 6 |
| b244 | house | 108 | 100 % | 7.4 | generated | 1 | generated | 0 of 5 |
| b245 | house | 98 | 100 % | 10.1 | generated | 2 (not all fitted) | generated | 0 of 4 |
| b246 | house | 88 | 81 % | 7.8 | generated | 3 (not all fitted) | generated | 0 of 4 |
| b247 | outbuilding | 56 | 0 % | default | generated | 1 | generated | 0 of 5 |
| b248 | house | 95 | 100 % | 7.4 | gable 37° | 3 | generated | 0 of 6 |
| b249 | outbuilding | 30 | 0 % | default | generated | 1 | generated | 0 of 4 |
| b250 | house | 70 | 100 % | 7.8 | generated | 1 | generated | 0 of 4 |
| b251 | house | 105 | 83 % | 6.6 | generated | 2 (not all fitted) | generated | 0 of 5 |
| b252 | house | 84 | 62 % | 6.7 | generated | 2 (not all fitted) | generated | 0 of 5 |
| b253 | house | 154 | 100 % | 7.7 | gable 17° | 2 | generated | 0 of 6 |
| b254 | house | 85 | 100 % | 7.2 | generated | 2 (not all fitted) | generated | 0 of 3 |
| b255 | house | 179 | 97 % | 6.7 | shed 14° | 3 | generated | 0 of 9 |
| b256 | outbuilding | 78 | 89 % | 3.2 | generated | 1 | generated | 0 of 5 |
| b257 | outbuilding | 62 | 100 % | 3.8 | flat 0° | 1 | generated | 0 of 5 |
| b258 | house | 99 | 100 % | 7.9 | gable 37° | 3 | generated | 0 of 6 |
| b259 | outbuilding | 55 | 100 % | 4.3 | gable 18° | 1 | generated | 0 of 6 |
| b260 | house | 90 | 100 % | 7.2 | gable 24° | 1 | generated | 0 of 5 |
| b261 | outbuilding | 30 | 95 % | 3.3 | gable 37° | 1 | generated | 0 of 4 |
| b262 | outbuilding | 26 | 100 % | 2.8 | gable 21° | 1 | generated | 0 of 4 |
| b263 | outbuilding | 67 | 100 % | 5.0 | gable 27° | 2 (not all fitted) | generated | 0 of 4 |
| b264 | house | 106 | 100 % | 6.7 | gable 23° | 3 | generated | 0 of 8 |
| b265 | house | 99 | 100 % | 7.8 | gable 32° | 1 | photo | 0 of 5 |
| b266 | house | 123 | 100 % | 5.3 | hip 26° | 3 (not all fitted) | generated | 0 of 8 |
| b267 | house | 147 | 100 % | 6.7 | gable 20° | 4 (not all fitted) | generated | 0 of 6 |
| b268 | house | 104 | 100 % | 7.1 | gable 33° | 3 | generated | 0 of 5 |
| b269 | outbuilding | 42 | 97 % | 3.8 | gable 31° | 1 | generated | 0 of 4 |
| b270 | house | 85 | 100 % | 7.4 | gable 41° | 2 | generated | 0 of 5 |
| b271 | house | 93 | 97 % | 6.7 | generated | 1 | generated | 0 of 4 |
| b272 | house | 137 | 98 % | 6.4 | generated | 3 | generated | 0 of 7 |
| b273 | outbuilding | 48 | 100 % | 4.2 | gable 16° | 2 | generated | 0 of 6 |
| b274 | outbuilding | 45 | 10 % | default | generated | 1 | generated | 0 of 4 |
| b275 | outbuilding | 44 | 100 % | 4.7 | gable 37° | 1 | generated | 0 of 4 |
| b276 | house | 109 | 100 % | 7.1 | gable 36° | 2 | generated | 0 of 4 |
| b277 | house | 134 | 100 % | 7.3 | gable 40° | 2 (not all fitted) | generated | 0 of 5 |
| b278 | house | 134 | 100 % | 7.4 | gable 29° | 2 | generated | 0 of 6 |
| b279 | house | 90 | 80 % | 6.4 | hip 55° | 3 (not all fitted) | generated | 0 of 5 |
| b280 | house | 117 | 98 % | 7.6 | generated | 2 | generated | 0 of 10 |
| b281 | outbuilding | 62 | 100 % | 6.8 | generated | 2 | generated | 0 of 6 |
| b282 | house | 118 | 100 % | 7.8 | generated | 2 | generated | 0 of 7 |
| b283 | house | 79 | 97 % | 7.2 | gable 40° | 3 (not all fitted) | generated | 0 of 4 |
| b284 | outbuilding | 42 | 100 % | 5.3 | gable 41° | 2 | generated | 0 of 4 |
| b285 | house | 87 | 40 % | 2.9 | generated | 2 (not all fitted) | generated | 0 of 5 |
| b286 | house | 142 | 100 % | 6.9 | gable 38° | 2 (not all fitted) | generated | 0 of 6 |
| b287 | house | 105 | 100 % | 7.1 | gable 28° | 1 | generated | 0 of 5 |
| b288 | outbuilding | 49 | 100 % | 3.9 | shed 15° | 2 | generated | 0 of 4 |
| b289 | house | 80 | 94 % | 7.2 | generated | 1 | generated | 0 of 5 |
| b290 | outbuilding | 44 | 0 % | default | generated | 1 | generated | 0 of 4 |
| b291 | house | 180 | 100 % | 10.2 | generated | 4 (not all fitted) | generated | 0 of 7 |
| b292 | industrial | 316 | 100 % | 11.5 | generated | 3 (not all fitted) | photo | 2 of 5 |
| b293 | house | 213 | 100 % | 7.6 | gable 34° | 1 | generated | 0 of 4 |
| b294 | terrace | 116 | 100 % | 6.0 | gable 9° | 1 | photo | 1 of 4 |
| b295 | outbuilding | 104 | 98 % | 4.7 | gable 32° | 1 | generated | 0 of 4 |
| b296 | outbuilding | 90 | 100 % | 4.8 | shed 10° | 1 | generated | 0 of 4 |
| b297 | outbuilding | 36 | 100 % | 4.2 | gable 37° | 1 | generated | 0 of 4 |
| b298 | civic | 316 | 100 % | 10.6 | hip 25° | 3 | photo | 2 of 5 |
| b299 | outbuilding | 31 | 100 % | 4.0 | gable 37° | 1 | generated | 0 of 4 |
| b300 | civic | 222 | 100 % | 10.8 | hip 22° | 2 | generated | 0 of 6 |
| b301 | house | 129 | 100 % | 7.1 | generated | 2 (not all fitted) | photo | 0 of 8 |
| b302 | house | 150 | 100 % | 8.0 | generated | 3 | photo | 2 of 7 |
| b303 | outbuilding | 18 | 60 % | 2.9 | shed 54° | 1 | photo | 0 of 4 |
| b304 | civic | 209 | 100 % | 9.6 | gable 32° | 2 | photo | 0 of 10 |
| b305 | outbuilding | 38 | 92 % | 8.0 | shed 25° | 2 (not all fitted) | generated | 0 of 4 |
| b306 | house | 77 | 100 % | 7.2 | generated | 2 | photo | 3 of 4 |
| b307 | retail | 338 | 100 % | 8.0 | gable 12° | 2 (not all fitted) | photo | 0 of 6 |
| b308 | retail | 173 | 95 % | 5.4 | shed 13° | 2 | generated | 0 of 9 |
| b309 | outbuilding | 84 | 100 % | 4.2 | gable 21° | 1 | generated | 0 of 4 |
| b310 | outbuilding | 40 | 100 % | 3.2 | hip 24° | 1 | generated | 0 of 4 |
| b311 | school | 193 | 100 % | 12.0 | hip 44° | 3 | generated | 0 of 7 |
| b312 | outbuilding | 20 | 100 % | 2.8 | flat 0° | 1 | photo | 0 of 4 |
| b313 | house | 120 | 100 % | 8.8 | hip 21° | 2 | photo | 2 of 4 |
| b314 | house | 95 | 100 % | 8.1 | hip 19° | 2 (not all fitted) | generated | 0 of 5 |
| b315 | house | 86 | 99 % | 7.8 | gable 50° | 3 | photo | 0 of 6 |
| b316 | outbuilding | 67 | 74 % | 5.5 | shed 25° | 2 (not all fitted) | photo | 0 of 7 |
| b317 | outbuilding | 15 | 100 % | 4.1 | shed 47° | 1 | photo | 0 of 2 |
| b318 | outbuilding | 74 | 100 % | 5.8 | shed 21° | 2 | generated | 0 of 5 |
| b319 | house | 86 | 93 % | 8.0 | generated | 3 (not all fitted) | photo | 1 of 4 |
| b320 | outbuilding | 56 | 100 % | 4.3 | gable 35° | 1 | generated | 0 of 4 |
| b321 | outbuilding | 58 | 0 % | default | generated | 1 | generated | 0 of 5 |
| b322 | outbuilding | 50 | 100 % | 4.5 | hip 39° | 1 | generated | 0 of 5 |
| b323 | outbuilding | 44 | 100 % | 3.6 | gable 20° | 1 | generated | 0 of 4 |
| b324 | outbuilding | 38 | 100 % | 3.1 | gable 18° | 1 | generated | 0 of 4 |
| b325 | outbuilding | 37 | 100 % | 5.5 | shed 30° | 1 | photo | 0 of 4 |
| b326 | outbuilding | 47 | 100 % | 3.2 | gable 21° | 1 | generated | 0 of 4 |
| b327 | outbuilding | 68 | 100 % | 5.4 | generated | 1 | generated | 0 of 5 |
| b328 | school | 219 | 100 % | 4.4 | gable 22° | 1 | generated | 0 of 4 |
| b329 | outbuilding | 27 | 100 % | 3.4 | gable 16° | 1 | generated | 0 of 4 |
| b330 | house | 144 | 100 % | 6.6 | hip 30° | 2 | generated | 0 of 7 |
| b331 | outbuilding | 43 | 100 % | 4.4 | gable 34° | 1 | generated | 0 of 4 |
| b332 | outbuilding | 75 | 100 % | 4.3 | gable 26° | 1 | generated | 0 of 4 |
| b333 | outbuilding | 62 | 98 % | 4.5 | gable 36° | 1 | generated | 0 of 4 |
| b334 | outbuilding | 64 | 100 % | 5.3 | gable 41° | 1 | generated | 0 of 4 |
| b335 | outbuilding | 80 | 100 % | 5.2 | gable 36° | 1 | generated | 0 of 4 |
| b336 | house | 171 | 28 % | 3.4 | flat 0° | 2 | photo | 0 of 6 |
| b337 | house | 137 | 100 % | 6.9 | hip 15° | 1 | generated | 0 of 4 |
| b338 | outbuilding | 50 | 100 % | 4.8 | gable 33° | 1 | photo | 0 of 4 |
| b339 | outbuilding | 52 | 100 % | 4.8 | gable 28° | 1 | generated | 0 of 4 |
| b340 | outbuilding | 64 | 92 % | 4.8 | gable 37° | 1 | generated | 0 of 4 |
| b341 | house | 130 | 100 % | 7.0 | gable 11° | 1 | generated | 0 of 5 |
| b342 | outbuilding | 18 | 100 % | 3.8 | flat 0° | 1 | generated | 0 of 4 |
| b343 | house | 111 | 100 % | 7.1 | gable 40° | 2 | generated | 0 of 5 |
| b344 | house | 171 | 100 % | 6.9 | gable 25° | 2 | generated | 0 of 5 |
| b345 | house | 136 | 100 % | 6.5 | gable 24° | 2 | generated | 0 of 9 |
| b346 | outbuilding | 51 | 100 % | 3.2 | gable 22° | 1 | generated | 0 of 4 |
| b347 | outbuilding | 64 | 9 % | default | generated | 1 | generated | 0 of 6 |
| b348 | house | 123 | 100 % | 4.5 | generated | 2 | generated | 0 of 7 |
| b349 | house | 119 | 100 % | 6.7 | gable 34° | 3 (not all fitted) | generated | 0 of 7 |
| b350 | house | 132 | 100 % | 6.4 | gable 26° | 2 | generated | 0 of 4 |
| b351 | house | 78 | 100 % | 6.1 | gable 40° | 1 | generated | 0 of 4 |
| b352 | outbuilding | 30 | 100 % | 3.4 | gable 21° | 1 | generated | 0 of 4 |
| b353 | outbuilding | 40 | 100 % | 3.6 | gable 23° | 1 | generated | 0 of 4 |
| b354 | outbuilding | 121 | 85 % | 3.9 | shed 16° | 2 | generated | 0 of 7 |
| b355 | house | 206 | 100 % | 5.2 | gable 16° | 3 | generated | 0 of 9 |
| b356 | outbuilding | 8 | 100 % | 2.4 | generated | 1 | generated | 0 of 2 |
| b357 | house | 116 | 100 % | 6.2 | gable 30° | 1 | generated | 0 of 5 |
| b358 | retail | 1311 | 100 % | 9.8 | generated | 5 (not all fitted) | photo | 0 of 13 |
| b359 | house | 138 | 100 % | 7.2 | hip 43° | 1 | generated | 0 of 6 |
| b360 | house | 301 | 99 % | 7.8 | gable 34° | 4 | generated | 0 of 11 |
| b361 | outbuilding | 75 | 97 % | 5.1 | generated | 2 | generated | 0 of 4 |
| b362 | house | 214 | 99 % | 6.1 | gable 19° | 2 | generated | 0 of 7 |
| b363 | outbuilding | 61 | 9 % | default | generated | 1 | generated | 0 of 4 |
| b364 | outbuilding | 62 | 100 % | 4.2 | gable 33° | 1 | generated | 0 of 4 |
| b365 | outbuilding | 24 | 83 % | 3.4 | flat 0° | 1 | generated | 0 of 4 |
| b366 | outbuilding | 69 | 16 % | default | generated | 1 | generated | 0 of 4 |
| b367 | outbuilding | 60 | 95 % | 3.9 | gable 17° | 1 | generated | 0 of 4 |
| b368 | house | 127 | 100 % | 6.1 | gable 34° | 2 | generated | 0 of 4 |
| b369 | outbuilding | 59 | 100 % | 4.2 | gable 26° | 1 | generated | 0 of 4 |
| b370 | house | 118 | 100 % | 5.6 | gable 32° | 1 | generated | 0 of 6 |
| b371 | outbuilding | 68 | 100 % | 4.1 | gable 25° | 1 | generated | 0 of 4 |
| b372 | house | 208 | 100 % | 6.1 | hip 16° | 2 | generated | 0 of 9 |
| b373 | outbuilding | 47 | 60 % | 3.2 | gable 42° | 1 | generated | 0 of 4 |
| b374 | house | 118 | 100 % | 6.6 | gable 38° | 1 | generated | 0 of 7 |
| b375 | house | 149 | 98 % | 7.4 | gable 34° | 3 (not all fitted) | generated | 0 of 7 |
| b376 | house | 126 | 100 % | 6.7 | gable 26° | 1 | generated | 0 of 4 |
| b377 | apartments | 314 | 100 % | 11.6 | gable 21° | 3 | photo | 0 of 9 |
| b378 | house | 124 | 100 % | 6.5 | gable 30° | 2 | generated | 0 of 4 |
| b379 | house | 165 | 100 % | 10.3 | gable 27° | 2 | photo | 2 of 6 |
| b380 | house | 100 | 100 % | 6.8 | gable 40° | 2 | generated | 0 of 6 |
| b381 | house | 129 | 100 % | 7.3 | gable 32° | 1 | generated | 0 of 5 |
| b382 | house | 279 | 100 % | 8.9 | shed 12° | 1 | generated | 0 of 4 |
| b383 | house | 145 | 100 % | 7.3 | gable 34° | 1 | generated | 0 of 4 |
| b384 | house | 140 | 96 % | 6.2 | generated | 2 | generated | 0 of 6 |
| b385 | house | 123 | 77 % | 5.2 | gable 32° | 2 (not all fitted) | generated | 0 of 6 |
| b386 | house | 149 | 100 % | 5.1 | gable 18° | 1 | generated | 0 of 5 |
| b387 | house | 161 | 100 % | 7.4 | generated | 4 (not all fitted) | generated | 0 of 7 |
| b388 | house | 237 | 100 % | 6.4 | gable 18° | 2 | generated | 0 of 7 |
| b389 | house | 145 | 93 % | 6.6 | generated | 3 (not all fitted) | generated | 0 of 6 |
| b390 | house | 156 | 98 % | 6.7 | generated | 3 | generated | 0 of 9 |
| b391 | house | 188 | 100 % | 8.0 | gable 9° | 1 | photo | 1 of 6 |
| b392 | outbuilding | 53 | 100 % | 5.0 | gable 37° | 1 | generated | 0 of 4 |
| b393 | terrace | 130 | 100 % | 5.3 | gable 26° | 1 | generated | 0 of 4 |
| b394 | outbuilding | 86 | 100 % | 4.2 | gable 18° | 1 | generated | 0 of 4 |
| b395 | outbuilding | 42 | 100 % | 3.2 | gable 14° | 1 | generated | 0 of 5 |
| b396 | house | 248 | 87 % | 6.3 | generated | 2 | generated | 0 of 5 |
| b397 | house | 110 | 100 % | 8.3 | gable 40° | 1 | generated | 0 of 4 |
| b398 | house | 130 | 100 % | 6.3 | gable 22° | 2 | generated | 0 of 10 |
| b399 | house | 69 | 92 % | 4.8 | gable 21° | 1 | generated | 0 of 4 |
| b400 | house | 149 | 100 % | 7.2 | generated | 1 | generated | 0 of 6 |
| b401 | outbuilding | 50 | 100 % | 5.2 | generated | 1 | generated | 0 of 4 |
| b402 | outbuilding | 32 | 100 % | 4.0 | shed 12° | 1 | generated | 0 of 4 |
| b403 | outbuilding | 61 | 100 % | 5.1 | gable 34° | 1 | generated | 0 of 4 |
| b404 | house | 205 | 83 % | 6.0 | hip 37° | 3 | generated | 0 of 6 |
| b405 | house | 97 | 100 % | 6.9 | gable 34° | 1 | generated | 0 of 5 |
| b406 | outbuilding | 67 | 100 % | 4.8 | gable 34° | 1 | generated | 0 of 4 |
| b407 | outbuilding | 58 | 91 % | 3.0 | gable 16° | 1 | generated | 0 of 4 |
| b408 | apartments | 498 | 100 % | 11.9 | flat 0° | 6 | photo | 0 of 12 |
| b409 | house | 246 | 100 % | 7.2 | generated | 4 | generated | 0 of 10 |
| b410 | outbuilding | 48 | 100 % | 3.6 | gable 21° | 1 | generated | 0 of 4 |
| b411 | retail | 91 | 100 % | 8.0 | gable 37° | 1 | photo | 2 of 4 |
| b412 | outbuilding | 45 | 94 % | 3.5 | hip 32° | 1 | generated | 0 of 4 |
| b413 | outbuilding | 71 | 100 % | 5.7 | gable 27° | 1 | photo | 0 of 4 |
| b414 | house | 195 | 100 % | 7.5 | generated | 4 | generated | 0 of 10 |
| b415 | outbuilding | 58 | 88 % | 3.7 | gable 21° | 1 | generated | 0 of 4 |
| b416 | house | 8 | 100 % | 2.7 | generated | 1 | generated | 0 of 0 |
| b417 | outbuilding | 70 | 100 % | 5.1 | flat 0° | 1 | photo | 0 of 4 |
