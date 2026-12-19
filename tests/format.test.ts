import { describe, expect, it } from 'vitest'
import { changeSummary, formatEventDate, ofName, parseChange, isOver, joinNames, parseNames, shiftWeeks, ticketDate, ticketTime, weeksUntilFuture } from '../src/lib/format'

describe('formatEventDate', () => {
  it('met une majuscule à la date de fin quand elle est un autre jour', () => {
    const out = formatEventDate('2026-12-05T19:00:00', '2026-12-06T01:00:00')
    expect(out).toMatch(/^Samedi 5 décembre à 19:00 → Dimanche 6 décembre à 01:00$/)
  })
})

describe('billet', () => {
  it('formate la date en abrégé', () => {
    expect(ticketDate('2026-12-01T20:00:00')).toBe('MAR 01.12')
  })
  it('donne l’heure, avec la fin si elle est le même jour', () => {
    expect(ticketTime('2026-12-01T20:00:00')).toBe('20:00')
    expect(ticketTime('2026-12-01T20:00:00', '2026-12-01T23:30:00')).toBe('20:00 – 23:30')
    expect(ticketTime('2026-12-05T19:00:00', '2026-12-06T01:00:00')).toBeNull()
  })
})

describe('prénoms', () => {
  it('découpe une liste collée', () => {
    expect(parseNames('Alex, Inès et Sam\nLéa ; Jo')).toEqual(['Alex', 'Inès', 'Sam', 'Léa', 'Jo'])
    expect(parseNames('Bernadette')).toEqual(['Bernadette'])
  })

  it('assemble une liste en français', () => {
    expect(joinNames(['Alex'])).toBe('Alex')
    expect(joinNames(['Alex', 'Inès'])).toBe('Alex et Inès')
    expect(joinNames(['Alex', 'Inès', 'Sam'])).toBe('Alex, Inès et Sam')
  })
})

describe('changeSummary', () => {
  const iso = (local: string) => new Date(local).toISOString()
  const base = { starts_at: iso('2026-12-05T20:00:00'), ends_at: null, location: 'Chez moi' }

  it('rien d’important : null', () => {
    expect(changeSummary(base, { ...base })).toBeNull()
    expect(changeSummary(base, { ...base, location: ' Chez moi ' })).toBeNull()
  })

  it('nouvelle heure le même jour', () => {
    expect(changeSummary(base, { ...base, starts_at: iso('2026-12-05T21:00:00') })).toBe(
      'Nouvelle heure : 21:00 (avant : 20:00)',
    )
  })

  it('nouvelle date, avec ou sans changement d’heure', () => {
    expect(changeSummary(base, { ...base, starts_at: iso('2026-12-12T20:00:00') })).toBe(
      'Nouvelle date : samedi 12 décembre à 20:00 (avant : samedi 5 décembre)',
    )
    expect(changeSummary(base, { ...base, starts_at: iso('2026-12-12T19:00:00') })).toBe(
      'Nouvelle date : samedi 12 décembre à 19:00 (avant : samedi 5 décembre à 20:00)',
    )
  })

  it('une fin qui suit le début (même durée) n’ajoute pas de ligne', () => {
    const before = { ...base, ends_at: iso('2026-12-05T23:00:00') }
    const after = { ...base, starts_at: iso('2026-12-12T20:00:00'), ends_at: iso('2026-12-12T23:00:00') }
    expect(changeSummary(before, after)).toBe('Nouvelle date : samedi 12 décembre à 20:00 (avant : samedi 5 décembre)')
    // Durée changée : la fin est signalée
    expect(changeSummary(before, { ...after, ends_at: iso('2026-12-13T01:00:00') })).toContain('Fin : dimanche 13 décembre à 01:00')
  })

  it('fin et lieu, une ligne par changement', () => {
    const after = { ...base, ends_at: iso('2026-12-05T23:00:00'), location: 'Bar du Marché' }
    expect(changeSummary(base, after)).toBe('Fin : 23:00\nNouveau lieu : Bar du Marché (avant : Chez moi)')
    expect(changeSummary(after, { ...after, ends_at: null, location: null })).toBe('Plus d’heure de fin\nLieu à préciser')
    expect(changeSummary({ ...base, location: null }, base)).toBe('Lieu : Chez moi')
  })
})

describe('parseChange', () => {
  it('sépare nouvelle et ancienne valeur, ancien format compris', () => {
    expect(parseChange('Nouvelle heure : 21:30 (avant : 20:00)\nNouveau lieu : Bar du coin (avant : Chez moi, Lyon)')).toEqual([
      { label: 'Heure', value: '21:30', before: '20:00' },
      { label: 'Lieu', value: 'Bar du coin', before: 'Chez moi, Lyon' },
    ])
    expect(parseChange('Nouvelle date : jeudi 31 décembre à 20:00 (au lieu du samedi 26 décembre)')).toEqual([
      { label: 'Date', value: 'jeudi 31 décembre à 20:00', before: 'samedi 26 décembre' },
    ])
    expect(parseChange('Fin : 23:00\nLieu à préciser')).toEqual([
      { label: 'Fin', value: '23:00', before: null },
      { label: '', value: 'Lieu à préciser', before: null },
    ])
  })
})

describe('ofName', () => {
  it('élide devant une voyelle, et sans prénom parle de l’organisateur', () => {
    expect(ofName('Camille')).toBe('de Camille')
    expect(ofName('Alex')).toBe('d’Alex')
    expect(ofName('Hugo')).toBe('d’Hugo')
    expect(ofName('Organisateur')).toBe('de l’organisateur')
    expect(ofName('')).toBe('de l’organisateur')
  })
})

describe('dupliquer : date de la copie', () => {
  it('une semaine plus tard, à la même heure locale', () => {
    const start = new Date('2026-12-03T20:00:00').toISOString()
    const copy = new Date(shiftWeeks(start, 1))
    expect([copy.getDate(), copy.getHours()]).toEqual([10, 20])
  })

  it('avance de semaine en semaine jusqu’à une date future', () => {
    const start = new Date('2026-11-01T20:00:00').toISOString()
    const now = new Date('2026-11-20T12:00:00').getTime()
    expect(weeksUntilFuture(start, now)).toBe(3)
    expect(weeksUntilFuture(new Date('2026-12-24T20:00:00').toISOString(), now)).toBe(1)
  })
})

describe('isOver', () => {
  const at = (local: string) => new Date(local).getTime()
  it('en cours : pas terminé, jusqu’à la fin', () => {
    const e = { starts_at: new Date('2026-12-05T18:00:00').toISOString(), ends_at: new Date('2026-12-05T23:00:00').toISOString() }
    expect(isOver(e, at('2026-12-05T19:00:00'))).toBe(false)
    expect(isOver(e, at('2026-12-05T23:30:00'))).toBe(true)
  })

  it('sans heure de fin : terminé le lendemain', () => {
    const e = { starts_at: new Date('2026-12-05T20:00:00').toISOString(), ends_at: null }
    expect(isOver(e, at('2026-12-05T22:00:00'))).toBe(false)
    expect(isOver(e, at('2026-12-06T08:00:00'))).toBe(true)
  })
})
