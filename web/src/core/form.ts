// What the page does to the form before generating (spec/level-generator.md §1: the app trims fields and fills
// defaults; the generator uses the values as given). Defaults match the iOS app.
import type { Difficulty, GameForm } from './generator.ts';

export const FORM_DEFAULTS = {
  title: 'My Quest',
  heroName: 'Hero',
  villain: 'baddies',
  collectible: 'stars',
  story: '',
} as const;

export interface FormInput {
  title?: string;
  heroName?: string;
  villain?: string;
  collectible?: string;
  difficulty?: Difficulty;
  story?: string;
}

export function cleanForm(input: FormInput): GameForm {
  const clean = (v: string | undefined, fallback: string) => (v ?? '').trim() || fallback;
  return {
    title: clean(input.title, FORM_DEFAULTS.title),
    heroName: clean(input.heroName, FORM_DEFAULTS.heroName),
    villain: clean(input.villain, FORM_DEFAULTS.villain),
    collectible: clean(input.collectible, FORM_DEFAULTS.collectible),
    difficulty: input.difficulty ?? 'easy',
    story: clean(input.story, FORM_DEFAULTS.story),
  };
}
