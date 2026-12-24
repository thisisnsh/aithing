/**
 * What the stage shows: a phone's worth of made-up things, and what happens to them when you ask.
 * Every answer here is something the app can do today.
 */
export type Item =
  | { id: string; kind: 'photo'; art: string; variant?: number }
  | { id: string; kind: 'doc'; name: string; better?: string; title: string; lines: string[]; mark?: number }
  | { id: string; kind: 'shot'; title: string; lines: string[] }
  | { id: string; kind: 'mail'; from: string; text: string }
  | { id: string; kind: 'event'; when: string; moved?: string; title: string }
  | { id: string; kind: 'person'; name: string };

export const items: Item[] = [
  { id: 'boat', kind: 'photo', art: 'boat' },
  { id: 'scan1', kind: 'doc', name: 'scan_0042.pdf', better: 'Rental agreement 2026.pdf', title: 'Rental agreement', lines: ['This agreement begins on', 'January 1, 2026 and ends on', 'December 31, 2027.', 'The tenant must give three', 'months’ notice in writing.'], mark: 2 },
  { id: 'mNews1', kind: 'mail', from: 'Shoes & More', text: '48 hours only: 20% off' },
  { id: 'm1', kind: 'photo', art: 'mountain', variant: 1 },
  { id: 'pass', kind: 'shot', title: 'BOS  LIS', lines: ['Fri, January 8', '9:40 PM', 'Gate B12', 'Seat 21A'] },
  { id: 'dentist', kind: 'event', when: 'Mon 2:00 PM', title: 'Dentist' },
  { id: 'cake', kind: 'photo', art: 'cake' },
  { id: 'm2', kind: 'photo', art: 'mountain', variant: 2 },
  { id: 'mMia', kind: 'mail', from: 'Mia', text: 'Are we still on for Saturday?' },
  { id: 'code1', kind: 'shot', title: '493 021', lines: ['is your login', 'code.'] },
  { id: 'scan2', kind: 'doc', name: 'IMG_2231.pdf', better: 'Dishwasher warranty.pdf', title: 'Warranty', lines: ['Covers parts and labor for', 'two years from the date of', 'purchase.'] },
  { id: 'm3', kind: 'photo', art: 'mountain', variant: 3 },
  { id: 'flight', kind: 'event', when: 'Fri 9:40 PM', title: 'Flight to Lisbon' },
  { id: 'dog', kind: 'photo', art: 'dog' },
  { id: 'm4', kind: 'photo', art: 'mountain', variant: 4 },
  { id: 'sam', kind: 'person', name: 'Sam' },
  { id: 'rec1', kind: 'shot', title: 'Harbor Hardware', lines: ['Screws    8.40', 'Paint    31.90', 'Total    40.30'] },
  { id: 'mLand', kind: 'mail', from: 'Landlord', text: 'Please confirm by the 5th' },
  { id: 'm5', kind: 'photo', art: 'mountain' },
  { id: 'hotel', kind: 'doc', name: 'booking.pdf', better: 'Hotel in Lisbon.pdf', title: 'Hotel Aurora', lines: ['January 9 to 14', 'Check-in from 3 PM', 'Breakfast included'], mark: 1 },
  { id: 'beach', kind: 'photo', art: 'beach' },
  { id: 'review', kind: 'event', when: 'Mon 2:30 PM', moved: 'Mon 4:00 PM', title: 'Design review' },
  { id: 'm6', kind: 'photo', art: 'mountain', variant: 6 },
  { id: 'mNews2', kind: 'mail', from: 'Weekly digest', text: '12 stories you missed' },
  { id: 'scan3', kind: 'doc', name: 'document(3).docx', better: 'Cover letter, March.docx', title: 'Dear Ms. Okafor,', lines: ['I’m writing to apply for the', 'role you posted last week.'] },
  { id: 'tree', kind: 'photo', art: 'tree' },
  { id: 'm7', kind: 'photo', art: 'mountain', variant: 7 },
  { id: 'dinner', kind: 'event', when: 'Sat 7:00 PM', title: 'Dinner with Sam' },
  { id: 'code2', kind: 'shot', title: '110 774', lines: ['Don’t share this', 'code.'] },
  { id: 'mHotel', kind: 'mail', from: 'Hotel Aurora', text: 'Your stay, January 9 to 14' },
  { id: 'city', kind: 'photo', art: 'city' },
  { id: 'm8', kind: 'photo', art: 'mountain', variant: 8 },
  { id: 'scan4', kind: 'doc', name: 'download-7.pdf', better: 'Electric bill, May.pdf', title: 'Electricity', lines: ['May', 'Amount due: 64.10', 'Pay by May 28'] },
  { id: 'mia', kind: 'person', name: 'Mia' },
  { id: 'bday', kind: 'event', when: 'In 6 days', title: 'Sam’s birthday' },
  { id: 'm9', kind: 'photo', art: 'mountain', variant: 9 },
  { id: 'rec2', kind: 'shot', title: 'Corner Café', lines: ['Flat white  4.50', 'Total       4.50'] },
  { id: 'mSam', kind: 'mail', from: 'Sam', text: 'Bring the photos from the lake!' },
];

export interface Case { ask: string; answer: string; note: string; link: string; more: string }

export const cases: Record<string, Case> = {
  lisbon: { ask: 'Get me ready for Lisbon', answer: 'You fly Friday at 9:40 PM, seat 21A. Check-in is Saturday from 3.', note: 'Put together from a screenshot, a PDF, an email and your calendar.', link: '/use-cases/trips/', more: 'Trips' },
  lease: { ask: 'When does my lease end?', answer: 'December 31, 2027.', note: 'It was on page one of scan_0042.pdf. Of course it was.', link: '/features/ask/', more: 'Ask' },
  boat: { ask: 'That boat in Greece, at sunset', answer: 'This one.', note: 'It has no caption and no album. It was found by what’s in the picture.', link: '/features/photos/', more: 'Photos' },
  mountain: { ask: 'I took nine photos of one mountain', answer: 'This is the sharpest. The rest can go.', note: 'Or stay. Nothing is deleted until you say so.', link: '/features/photos/', more: 'Photos' },
  monday: { ask: 'Is Monday going to work?', answer: 'Not yet. Two things overlap at 2:30. You’re free at 4.', note: 'It checked every calendar you turned on. The review moves when you approve.', link: '/features/calendar/', more: 'Calendar' },
  scans: { ask: 'What are all these scans?', answer: 'A lease, a warranty, a cover letter and an electric bill.', note: 'It read them so you don’t have to. The new names are ready to approve.', link: '/features/files/', more: 'Files' },
  reply: { ask: 'Who’s still waiting for me?', answer: 'Mia, about Saturday. Your landlord, by the 5th.', note: 'Thirty days of Gmail, down to two people.', link: '/features/mail/', more: 'Mail' },
  sam: { ask: 'What’s coming up with Sam?', answer: 'Dinner on Saturday, and a birthday in six days.', note: 'That leaves time to find a present.', link: '/features/people/', more: 'People' },
  piles: { ask: 'What are all these screenshots?', answer: 'Two receipts, a boarding pass and two dead login codes.', note: 'The codes are safe to throw out. You get the last word.', link: '/use-cases/screenshots/', more: 'Screenshots' },
  receipts: { ask: 'Collect my receipts and warranties', answer: 'Two receipts and a warranty.', note: 'Save it as a Thing of your own and run it whenever you like.', link: '/features/custom-things/', more: 'Make your own' },
};
