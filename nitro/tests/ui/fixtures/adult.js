// saizen-adult-catalog-v6
// A stand-in adult source for simulator checks: made-up titles, landscape photos and Apple's sample stream.
var names = ['Paper Lanterns', 'Harbour Lights', 'The Glass Orchard', 'Slow Tide', 'Northern Rooms', 'After the Rain', 'Quiet Signal', 'Copper Moon', 'Velvet Static', 'Long Way Home']
function show(i) {
  return { title: names[i], url: 'https://example.org/show/' + i, image: 'https://picsum.photos/seed/saizen' + i + '/400/600' }
}
function searchResults(query) {
  var q = String(query).toLowerCase()
  if (q === 'nothing') return Promise.resolve(JSON.stringify([]))
  if (q === 'broken') return Promise.reject(new Error('Fixture error'))
  var named = names.map(function (_, i) { return i }).filter(function (i) { return names[i].toLowerCase().indexOf(q) >= 0 })
  var shift = q.length % 5
  var all = names.map(function (_, i) { return (i + shift) % names.length })
  return Promise.resolve(JSON.stringify((named.length ? named : all).map(show)))
}
function getHomeSections() { return Promise.resolve(JSON.stringify([])) }
function getGenres() { return Promise.resolve(JSON.stringify(['Drama', 'Romance', 'Fantasy', 'Vanilla', 'Yuri', 'Uncensored', 'Office Ladies'].map(function (name) { return { name: name } }))) }
function extractEpisodes(url) {
  if (/9$/.test(url)) return Promise.resolve(JSON.stringify([]))
  return Promise.resolve(JSON.stringify([1, 2, 3, 4].map(function (n) { return { number: n, url: url + '/ep/' + n } })))
}
function extractStreamUrl(url) {
  if (/4$/.test(url)) return Promise.resolve(JSON.stringify({ streams: [] }))
  return Promise.resolve(JSON.stringify({ streams: [{ title: 'Fixture', streamUrl: 'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8', quality: '1080p', headers: {} }] }))
}
