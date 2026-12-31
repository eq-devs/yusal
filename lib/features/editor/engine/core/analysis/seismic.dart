/// Seismic intensity by MSK-64(K) of the towns the price regions are named
/// after: СП РК 2.03-30-2017* "Строительство в сейсмических зонах",
/// appendix Б, maps ОСЗ-2475 and ОСЗ-22475.
///
/// Only towns at 7 or more on either map are here. The ground of the plot
/// can change the figure, and a town not in the list is not said to be
/// safe: it is said to need checking.
const seismicSource = 'СП РК 2.03-30-2017*';

const seismicPoints = <String, (int, int)>{
  'almaty': (9, 9),
  'taraz': (8, 8),
  'shymkent': (7, 8),
  'oskemen': (7, 8),
  'kyzylorda': (6, 7),
};
