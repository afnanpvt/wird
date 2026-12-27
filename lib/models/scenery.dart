/// The places the reading timer and the player can show, each drawn by
/// `shaders/sky_<name>.frag`.
///
/// Persisted values are the enum name - do not rename existing entries.
enum Scenery {
  hills('Sunrise hills'),
  sea('Seaside'),
  desert('Desert'),
  lake('Sunset lake'),
  snow('Snowy night'),
  forest('Misty forest'),
  clouds('Above the clouds'),
  rain('Soft rain'),
  night('Moonlit sea'),
  aurora('Northern lights');

  final String displayName;

  const Scenery(this.displayName);
}
