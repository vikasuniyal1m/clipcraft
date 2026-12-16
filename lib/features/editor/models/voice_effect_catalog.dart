// InShot-style Voice Effect packs for original clip audio + tracks.

/// One voice-changer chip (pitch + optional FX id).
class VoiceEffectPreset {
  const VoiceEffectPreset({
    required this.id,
    required this.label,
    required this.pack,
    this.pitchSemitones = 0,
  });

  final String id;
  final String label;

  /// `character` or `hot`.
  final String pack;
  final double pitchSemitones;
}

const kVoiceEffectNone = VoiceEffectPreset(
  id: 'none',
  label: 'None',
  pack: 'character',
);

const kVoiceEffectCharacter = <VoiceEffectPreset>[
  kVoiceEffectNone,
  VoiceEffectPreset(id: 'boy', label: 'Boy', pack: 'character', pitchSemitones: 4),
  VoiceEffectPreset(id: 'man', label: 'Man', pack: 'character', pitchSemitones: -2),
  VoiceEffectPreset(id: 'girl', label: 'Girl', pack: 'character', pitchSemitones: 6),
  VoiceEffectPreset(id: 'alien', label: 'Alien', pack: 'character', pitchSemitones: 9),
  VoiceEffectPreset(id: 'robot', label: 'Robot', pack: 'character', pitchSemitones: -2),
  VoiceEffectPreset(id: 'deep', label: 'Deep', pack: 'character', pitchSemitones: -7),
];

const kVoiceEffectHot = <VoiceEffectPreset>[
  VoiceEffectPreset(id: 'telephone', label: 'Telephone', pack: 'hot'),
  VoiceEffectPreset(id: 'megaphone', label: 'Megaphone', pack: 'hot', pitchSemitones: 1),
  VoiceEffectPreset(id: 'radio', label: 'Radio', pack: 'hot'),
  VoiceEffectPreset(id: 'echo', label: 'Echo', pack: 'hot'),
  VoiceEffectPreset(id: 'electronic', label: 'Electronic', pack: 'hot', pitchSemitones: 3),
  VoiceEffectPreset(id: 'zombie', label: 'Zombie', pack: 'hot', pitchSemitones: -5),
  VoiceEffectPreset(id: 'diva', label: 'Diva', pack: 'hot', pitchSemitones: 5),
];

/// All presets (CHARACTER + HOT).
const kVoiceEffectAll = <VoiceEffectPreset>[
  ...kVoiceEffectCharacter,
  ...kVoiceEffectHot,
];

VoiceEffectPreset voiceEffectById(String? id) {
  if (id == null || id.isEmpty || id == 'none') return kVoiceEffectNone;
  for (final preset in kVoiceEffectAll) {
    if (preset.id == id) return preset;
  }
  // Legacy tone-panel ids.
  return switch (id) {
    'chipmunk' => const VoiceEffectPreset(
        id: 'chipmunk',
        label: 'Chipmunk',
        pack: 'character',
        pitchSemitones: 7,
      ),
    _ => kVoiceEffectNone,
  };
}
