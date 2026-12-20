import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

const INITIAL_MOODS = [
  {
    name: 'Happy',
    description: 'Uplifting, bright, and joyful tracks',
    genres: ['Pop', 'Dance', 'Upbeat'],
  },
  {
    name: 'Sad',
    description: 'Gentle, reflective, and emotional melodies',
    genres: ['Acoustic', 'Soft', 'Emotional'],
  },
  {
    name: 'Angry',
    description: 'High-energy rock and intense beats',
    genres: ['Rock', 'Energetic'],
  },
  {
    name: 'Relaxed',
    description: 'Calm lo-fi, ambient, and instrumental sounds',
    genres: ['Lo-fi', 'Ambient', 'Instrumental'],
  },
  {
    name: 'Neutral',
    description: 'Balanced, chill tracks for everyday listening',
    genres: ['Chill', 'General'],
  },
  {
    name: 'Surprise',
    description: 'Fresh discovery and energetic tracks',
    genres: ['Discovery', 'Energetic'],
  },
];

async function main(): Promise<void> {
  for (const mood of INITIAL_MOODS) {
    await prisma.mood.upsert({
      where: { name: mood.name },
      update: {
        description: mood.description,
        genres: mood.genres,
      },
      create: mood,
    });
  }
  console.log(`Seeded ${INITIAL_MOODS.length} Moodify mood categories safely.`);
}

main()
  .catch((err) => {
    console.error('Seed failed:', err);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
