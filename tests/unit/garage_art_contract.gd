extends RefCounted
## The public art ids of the modular garage (saves, audit tiles, `art_ids` metas) and the model / part behind each T0..T4 one, written out literally so that a change of an earlier
## tier is a test failure and not a silent re-baseline (tests/unit/test_garage_art_complete.gd). No class_name: use `preload`.

## "<faction> <slot> <family>": art ids of T1..T4 (the light family: T0, the starter, first).
const SLOTS: Dictionary = {
	"axis hull light": ["pz2", "gx_pz2_patrol", "luchs", "gx_ax_scout", "gx_ax_light4"],
	"axis hull medium": ["pz3", "pz4g", "panther", "gx_ax_medium4"],
	"axis hull heavy": ["gx_ax_heavy1", "gx_ax_heavy2", "tiger1", "gx_ax_heavy4"],
	"axis turret light": ["pz2", "pz2.T02", "luchs", "luchs.T02", "gx_ax_light4"],
	"axis turret medium": ["pz3", "pz4g", "panther", "gx_ax_medium4"],
	"axis turret heavy": ["gx_ax_heavy1", "gx_ax_heavy2", "tiger1", "gx_ax_heavy4"],
	"axis gun light": ["pz2", "pz2.G01", "pz3", "luchs.G02", "gx_ax_light4"],
	"axis gun medium": ["pz4g.G02", "pz4g", "panther", "gx_ax_medium4"],
	"axis gun heavy": ["stug3", "tiger1", "panther.G02", "gx_ax_heavy4"],
	"axis gun autocannon": ["gx_pz2_patrol.G_ax1", "luchs", "gx_pz2_patrol.G_ax3", "gx_ax_light4.G_ac4"],
	"axis gun howitzer": ["pz3.G01", "stug3.G03", "pz4g.G05", "gx_ax_heavy4.G_how4"],
	"allies hull light": ["stuart", "gx_stuart_patrol", "m24", "gx_al_scout", "gx_al_light4"],
	"allies hull medium": ["crusader", "m4_75", "comet", "gx_al_medium4"],
	"allies hull heavy": ["matilda2", "churchill", "pershing", "gx_al_heavy4"],
	"allies turret light": ["stuart", "gx_stuart_patrol", "m24", "m4_75.T02", "gx_al_light4"],
	"allies turret medium": ["crusader", "m4_75", "comet", "gx_al_medium4"],
	"allies turret heavy": ["matilda2", "churchill", "pershing", "gx_al_heavy4"],
	"allies gun light": ["stuart", "matilda2", "crusader", "m24", "gx_al_light4"],
	"allies gun medium": ["m4_75", "comet", "m4_75.G01", "gx_al_medium4"],
	"allies gun heavy": ["m4_75.G05", "pershing", "m4_75.G03", "gx_al_heavy4"],
	"allies gun autocannon": ["stuart.G01", "gx_stuart_patrol.G_al2", "gx_stuart_patrol.G_al3", "gx_al_light4.G_ac4"],
	"allies gun howitzer": ["crusader.G01", "churchill.G02", "m4_75.G04", "gx_al_heavy4.G_how4"],
}
## "<faction> <hull family>": "<casemate art id>|<hull art id>|<superstructure art id>" of T1..T4.
const CASEMATES: Dictionary = {
	"axis medium": ["stug3|stug3|stug3", "jagdpanzer_iv|pz4g.H02|pz4g.T02", "jagdpanther|panther.H01|panther.T02", "gx_ax_medium4_cm|gx_ax_medium4_cm|gx_ax_medium4_cm"],
	"axis heavy": ["gx_ax_heavy1_cm|gx_ax_heavy1_cm|gx_ax_heavy1_cm", "gx_ax_heavy2_cm|gx_ax_heavy2_cm|gx_ax_heavy2_cm", "gx_tiger1_cm|gx_tiger1_cm|gx_tiger1_cm", "gx_ax_heavy4_cm|gx_ax_heavy4_cm|gx_ax_heavy4_cm"],
	"allies medium": ["gx_crusader_cm|gx_crusader_cm|gx_crusader_cm", "gx_m4_75_cm|gx_m4_75_cm|gx_m4_75_cm", "gx_comet_cm|gx_comet_cm|gx_comet_cm", "gx_al_medium4_cm|gx_al_medium4_cm|gx_al_medium4_cm"],
	"allies heavy": ["gx_matilda2_cm|gx_matilda2_cm|gx_matilda2_cm", "gx_churchill_cm|gx_churchill_cm|gx_churchill_cm", "gx_pershing_cm|gx_pershing_cm|gx_pershing_cm", "gx_al_heavy4_cm|gx_al_heavy4_cm|gx_al_heavy4_cm"],
}
## "<faction> <slot> <family>": "<model>|<variants part>" of the same T0..T4 entries as [constant SLOTS].
const SLOT_SOURCES: Dictionary = {
	"axis hull light": ["pz2|", "gx_pz2_patrol|", "luchs|", "gx_ax_scout|", "gx_ax_light4|"],
	"axis hull medium": ["pz3|", "pz4g|", "panther|", "gx_ax_medium4|"],
	"axis hull heavy": ["gx_ax_heavy1|", "gx_ax_heavy2|", "tiger1|", "gx_ax_heavy4|"],
	"axis turret light": ["pz2|", "pz2|Turret_f_37", "luchs|", "luchs|Turret_l_50", "gx_ax_light4|"],
	"axis turret medium": ["pz3|", "pz4g|", "panther|", "gx_ax_medium4|"],
	"axis turret heavy": ["gx_ax_heavy1|", "gx_ax_heavy2|", "tiger1|", "gx_ax_heavy4|"],
	"axis gun light": ["pz2|", "pz2|Gun_kwk36_l45_37", "pz3|", "luchs|Gun_kwk39_l60", "gx_ax_light4|"],
	"axis gun medium": ["pz4g|Gun_kwk40_l43", "pz4g|", "panther|", "gx_ax_medium4|"],
	"axis gun heavy": ["stug3|", "tiger1|", "panther|Gun_pak43_3_l71_jagdpanther", "gx_ax_heavy4|"],
	"axis gun autocannon": ["gx_pz2_patrol|Gun_gx_ac_ax1", "luchs|", "gx_pz2_patrol|Gun_gx_ac_ax3", "gx_ax_light4|Gun_gx_ac_ax4"],
	"axis gun howitzer": ["pz3|Gun_kwk37_l24", "stug3|Gun_stuh42_105", "pz4g|Gun_stuh43_150", "gx_ax_heavy4|Gun_gx_how_ax4"],
	"allies hull light": ["stuart|", "gx_stuart_patrol|", "m24|", "gx_al_scout|", "gx_al_light4|"],
	"allies hull medium": ["crusader|", "m4_75|", "comet|", "gx_al_medium4|"],
	"allies hull heavy": ["matilda2|", "churchill|", "pershing|", "gx_al_heavy4|"],
	"allies turret light": ["stuart|", "gx_stuart_patrol|", "m24|", "m4_75|Turret_m10", "gx_al_light4|"],
	"allies turret medium": ["crusader|", "m4_75|", "comet|", "gx_al_medium4|"],
	"allies turret heavy": ["matilda2|", "churchill|", "pershing|", "gx_al_heavy4|"],
	"allies gun light": ["stuart|", "matilda2|", "crusader|", "m24|", "gx_al_light4|"],
	"allies gun medium": ["m4_75|", "comet|", "m4_75|Gun_m1a1_76", "gx_al_medium4|"],
	"allies gun heavy": ["m4_75|Gun_m7_3in", "pershing|", "m4_75|Gun_m3_90_m36", "gx_al_heavy4|"],
	"allies gun autocannon": ["stuart|Gun_m2hb_twin", "gx_stuart_patrol|Gun_gx_ac_al2", "gx_stuart_patrol|Gun_gx_ac_al3", "gx_al_light4|Gun_gx_ac_al4"],
	"allies gun howitzer": ["crusader|Gun_qf3in_how", "churchill|Gun_qf95_how", "m4_75|Gun_m4_105", "gx_al_heavy4|Gun_gx_how_al4"],
}
## "<faction> <hull family>": "<hull model>|<part>|<superstructure model>|<part>" of T1..T4.
const CASEMATE_SOURCES: Dictionary = {
	"axis medium": ["stug3||stug3|", "pz4g|Hull_jagdpanzer_iv|pz4g|Turret_jagdpanzer_iv", "panther|Hull_jagdpanther|panther|Turret_jagdpanther", "gx_ax_medium4_cm||gx_ax_medium4_cm|"],
	"axis heavy": ["gx_ax_heavy1_cm||gx_ax_heavy1_cm|", "gx_ax_heavy2_cm||gx_ax_heavy2_cm|", "gx_tiger1_cm||gx_tiger1_cm|", "gx_ax_heavy4_cm||gx_ax_heavy4_cm|"],
	"allies medium": ["gx_crusader_cm||gx_crusader_cm|", "gx_m4_75_cm||gx_m4_75_cm|", "gx_comet_cm||gx_comet_cm|", "gx_al_medium4_cm||gx_al_medium4_cm|"],
	"allies heavy": ["gx_matilda2_cm||gx_matilda2_cm|", "gx_churchill_cm||gx_churchill_cm|", "gx_pershing_cm||gx_pershing_cm|", "gx_al_heavy4_cm||gx_al_heavy4_cm|"],
}
## The 26 T5 assignments (checked once COMPLETE_MAX_TIER is 5): "<faction> <slot> <family>": art id.
const T5_SLOTS: Dictionary = {
	"axis hull light": "gx_ax_light5",
	"axis hull medium": "gx_ax_medium5",
	"axis hull heavy": "gx_ax_heavy5",
	"axis turret light": "gx_ax_light5",
	"axis turret medium": "gx_ax_medium5",
	"axis turret heavy": "gx_ax_heavy5",
	"axis gun light": "gx_ax_light5",
	"axis gun medium": "gx_ax_medium5",
	"axis gun heavy": "gx_ax_heavy5",
	"axis gun autocannon": "gx_ax_light5.G_ac5",
	"axis gun howitzer": "gx_ax_heavy5.G_how5",
	"allies hull light": "gx_al_light5",
	"allies hull medium": "gx_al_medium5",
	"allies hull heavy": "gx_al_heavy5",
	"allies turret light": "gx_al_light5",
	"allies turret medium": "gx_al_medium5",
	"allies turret heavy": "gx_al_heavy5",
	"allies gun light": "gx_al_light5",
	"allies gun medium": "gx_al_medium5",
	"allies gun heavy": "gx_al_heavy5",
	"allies gun autocannon": "gx_al_light5.G_ac5",
	"allies gun howitzer": "gx_al_heavy5.G_how5",
}
const T5_CASEMATES: Dictionary = {
	"axis medium": "gx_ax_medium5_cm|gx_ax_medium5_cm|gx_ax_medium5_cm",
	"axis heavy": "gx_ax_heavy5_cm|gx_ax_heavy5_cm|gx_ax_heavy5_cm",
	"allies medium": "gx_al_medium5_cm|gx_al_medium5_cm|gx_al_medium5_cm",
	"allies heavy": "gx_al_heavy5_cm|gx_al_heavy5_cm|gx_al_heavy5_cm",
}
