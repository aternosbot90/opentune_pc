import json
import os
import random

random.seed(42)

INTENT_TEMPLATES = {
    "pause": {
        "inputs": [
            "pause", "pause music", "pause the song", "stop music", "stop playing",
            "hold on", "ruko", "gaana roko", "band karo", "pause karo", "zara ruko bhai",
            "music band kar do", "gaana band karo", "रुको", "गाना रोको", "बंद करो",
        ],
        "action": {"type": "pause"},
        "replies": ["Paused.", "Music paused."],
    },
    "resume": {
        "inputs": [
            "resume", "play", "continue", "unpause", "resume music", "play the song",
            "resume the song", "resume this song", "resume track", "reusme", "reusme the song",
            "resum music", "continue playing", "play again",
            "chalao", "chalu karo", "gaana chalao", "wapas chalao", "resume karo bhai",
            "gaana shuru karo", "चालू करो", "गाना चलाओ",
        ],
        "action": {"type": "resume"},
        "replies": ["Resumed playback.", "Playing again."],
    },
    "next": {
        "inputs": [
            "next", "next song", "skip", "skip track", "change song", "next one",
            "agla gaana", "agla", "gaana badlo", "next lagao", "skip kardo yaar",
            "dusra gaana lagao", "अगला गाना", "गाना बदलो",
        ],
        "action": {"type": "next"},
        "replies": ["Skipping to next song.", "Next track coming up."],
    },
    "previous": {
        "inputs": [
            "previous", "prev", "previous song", "last song", "go back", "pichla gaana",
            "pichla", "peeche jao", "pichla wala lagao", "wapas pichla gaana", "पिछला गाना",
        ],
        "action": {"type": "previous"},
        "replies": ["Playing previous song.", "Back to the previous track."],
    },
    "restart": {
        "inputs": [
            "restart", "replay", "start over", "play again", "play from start",
            "shuru se chalao", "dubara chalao", "phir se bajao",
        ],
        "action": {"type": "restart"},
        "replies": ["Restarted the song."],
    },
    "shuffle_on": {
        "inputs": [
            "shuffle", "shuffle on", "turn on shuffle", "enable shuffle",
            "shuffle playlist", "mix it up", "shuffle kar do",
        ],
        "action": {"type": "shuffle", "value": True},
        "replies": ["Shuffle turned on."],
    },
    "shuffle_off": {
        "inputs": [
            "shuffle off", "turn off shuffle", "disable shuffle", "unshuffle",
            "shuffle band karo",
        ],
        "action": {"type": "shuffle", "value": False},
        "replies": ["Shuffle turned off."],
    },
    "repeat_one": {
        "inputs": [
            "repeat", "repeat one", "loop this song", "repeat this", "loop song",
            "ek hi gaana repeat karo", "loop pe lagao",
        ],
        "action": {"type": "repeat", "value": "one"},
        "replies": ["Repeating current song."],
    },
    "repeat_all": {
        "inputs": [
            "repeat all", "loop playlist", "repeat queue", "loop everything",
            "poori playlist repeat karo",
        ],
        "action": {"type": "repeat", "value": "all"},
        "replies": ["Repeating all songs."],
    },
    "repeat_off": {
        "inputs": [
            "repeat off", "stop repeat", "turn off loop", "no repeat",
            "repeat band karo",
        ],
        "action": {"type": "repeat", "value": "none"},
        "replies": ["Repeat turned off."],
    },
    "volume_up": {
        "inputs": [
            "volume up", "turn it up", "louder", "increase volume",
            "awaaz badhao", "tez karo", "thoda tez karo", "आवाज बढ़ाओ",
        ],
        "action": {"type": "volume_up"},
        "replies": ["Turned volume up."],
    },
    "volume_down": {
        "inputs": [
            "volume down", "turn it down", "quieter", "softer", "lower volume",
            "awaaz kam karo", "dheere karo", "thoda kam karo", "आवाज कम करो",
        ],
        "action": {"type": "volume_down"},
        "replies": ["Turned volume down."],
    },
    "mute": {
        "inputs": [
            "mute", "mute audio", "silence", "awaaz band", "mute karo",
        ],
        "action": {"type": "mute"},
        "replies": ["Muted."],
    },
    "unmute": {
        "inputs": [
            "unmute", "sound on", "restore volume", "awaaz chalu karo",
        ],
        "action": {"type": "unmute"},
        "replies": ["Unmuted."],
    },
    "like_song": {
        "inputs": [
            "like", "like this song", "love this track", "add to favorites",
            "is gaane ko like karo", "pasand aaya",
        ],
        "action": {"type": "like_current"},
        "replies": ["Added to your Liked Songs."],
    },
    "download_song": {
        "inputs": [
            "download", "download this song", "save offline", "cache this track",
            "is gaane ko download karo", "offline save karo",
        ],
        "action": {"type": "download_current"},
        "replies": ["Added to offline downloads."],
    },
    "video_mode": {
        "inputs": [
            "open video", "watch video", "video mode", "switch to video",
            "video chalao", "show music video", "video dikhao",
        ],
        "action": {"type": "navigate", "view": "video"},
        "replies": ["Switching to video mode."],
    },
    "open_library": {
        "inputs": [
            "open library", "show playlists", "go to library", "my downloads",
            "library kholo", "mere playlists dikhao", "downloaded songs dikhao",
        ],
        "action": {"type": "navigate", "view": "library"},
        "replies": ["Opened Library."],
    },
    "song_search": {
        "inputs": [
            "search song arijit singh", "search for kesariya", "find song 295",
            "search track brown rang", "find music by badshah", "search video pehli dafa",
            "gaana dhundo honey singh", "search karo sidhu moose wala", "find songs of diljit",
            "youtube pe song search karo", "gaana khojo", "search artist kishore kumar",
        ],
        "action": {"type": "song_search"},
        "replies": ["Searching songs for you."],
    },
    "web_search": {
        "inputs": [
            "search internet for artificial intelligence", "search google for weather today",
            "search online who is elon musk", "internet pe search karo india capital",
            "google pe dhundo bitcoin price", "who is arijit singh", "what is quantum computing",
            "tell me about taj mahal", "search web for space news", "find info about cricket world cup",
            "internet search python programming", "online search latest tech",
            "kya hai machine learning", "kaun hai virat kohli",
        ],
        "action": {"type": "web_search"},
        "replies": ["Searching the internet for you."],
    },
    "mood_drive": {
        "inputs": [
            "i am driving", "on a bike ride", "helmet on play something",
            "gaadi chala raha hu", "highway drive vibe", "road trip music", "bike ride songs",
        ],
        "action": {"type": "mood", "mood": "drive"},
        "replies": ["Eyes on the road! Queuing up a smooth driving mix."],
    },
    "mood_chill": {
        "inputs": [
            "i want to relax", "chill vibes", "sleepy mood", "late night lofi",
            "thoda shaant gaana", "neend aa rahi hai", "aaram karna hai", "lofi chalao",
        ],
        "action": {"type": "mood", "mood": "chill"},
        "replies": ["Time to unwind. Putting on a chill vibe for you."],
    },
    "mood_workout": {
        "inputs": [
            "gym time", "workout hype", "running music", "pump me up",
            "workout ke liye gaana", "energy chahiye", "gym songs lagao",
        ],
        "action": {"type": "mood", "mood": "workout"},
        "replies": ["Let's push hard! Starting high-energy tracks."],
    },
    "mood_sad": {
        "inputs": [
            "i feel sad", "lonely today", "mood kharab hai", "udaas hu",
            "heartbreak songs", "emotional vibe", "dukh bhare gaane",
        ],
        "action": {"type": "mood", "mood": "sad"},
        "replies": ["Sending good vibes your way. Playing something soothing."],
    },
    "smalltalk_greeting": {
        "inputs": [
            "hi", "hello", "hey", "heyy", "namaste", "namaskar", "good morning", "good afternoon",
            "good evening", "good night", "salam", "ram ram", "sat sri akal",
            "how are you", "kya haal hai", "kaise ho", "what's up", "sab badiya",
            "hello opentune", "hi buddy", "hey bro",
        ],
        "action": None,
        "replies": ["Hey! I'm OpenTune Mini, doing great and ready to DJ. Say a song, mood, or search!"],
    },
    "smalltalk_identity": {
        "inputs": [
            "who are you", "what is your name", "tum kaun ho", "aap kaun ho",
            "who made you", "tumhara naam kya hai",
        ],
        "action": None,
        "replies": ["I'm OpenTune Mini, your compact <100MB AI buddy with offline control and live internet search!"],
    },
    "smalltalk_joke": {
        "inputs": [
            "tell me a joke", "make me laugh", "joke sunao", "koi chutkula",
        ],
        "action": None,
        "replies": ["Why did the musician get locked out? Because he forgot his keys — C major and A minor!"],
    },
    "app_knowledge": {
        "inputs": [
            "what can you do", "help", "commands", "how to use opentune", "how to download songs",
            "how does offline mode work", "how to change theme", "what is monet theme",
            "how to sync youtube playlists", "how to switch to video", "how to edit lyrics",
            "how to convert lyrics to hinglish", "how to use wake word", "app features",
        ],
        "action": None,
        "replies": [
            "I know all of OpenTune: tap Download to cache songs offline, use Song|Video above cover, enable Monet Dynamic Theme in Appearance, or ask me to search songs or the internet!",
        ],
    },
    "open_lyrics": {
        "inputs": [
            "open lyrics", "show lyrics", "lyrics please", "what are the lyrics",
            "gaane ke lyrics dikhao", "lyrics dikhao", "lyrcs", "show song lyrics",
        ],
        "action": {"type": "navigate", "view": "lyrics"},
        "replies": ["Showing lyrics."],
    },
    "open_queue": {
        "inputs": [
            "open queue", "show queue", "what is next", "up next", "next in queue",
            "queue dikhao", "aage kaunsa gaana hai",
        ],
        "action": {"type": "navigate", "view": "queue"},
        "replies": ["Showing up next queue."],
    },
    "seek_forward": {
        "inputs": [
            "forward", "skip forward", "fast forward", "jump ahead",
            "aage badhao", "thoda aage karo",
        ],
        "action": {"type": "seek_forward", "seconds": 15},
        "replies": ["Skipped forward 15 seconds."],
    },
    "seek_backward": {
        "inputs": [
            "rewind", "go back 15 seconds", "skip backward", "back 10 seconds",
            "peeche karo", "thoda peeche karo",
        ],
        "action": {"type": "seek_backward", "seconds": 15},
        "replies": ["Rewound 15 seconds."],
    },
    "smalltalk_ack": {
        "inputs": [
            "ok", "okay", "alright", "fine", "got it", "understood", "cool", "nice",
            "acha", "theek hai", "haan", "yes", "yep", "yup", "sure", "samajh gaya",
            "ok bhai", "okay bro", "hm", "hmm", "great",
        ],
        "action": None,
        "replies": ["Got it! Tell me a song, mood, or ask me anything anytime."],
    },
    "smalltalk_bye": {
        "inputs": [
            "bye", "goodbye", "see you", "talk later", "good night", "chalta hu",
            "bye opentune", "stop listening", "band ho ja",
        ],
        "action": None,
        "replies": ["Catch you later! Enjoy your music."],
    },
    "smalltalk_status": {
        "inputs": [
            "what are you doing", "kya kar rahe ho", "are you there", "sun rahe ho",
            "you there", "hello there", "can you hear me",
        ],
        "action": None,
        "replies": ["I'm right here and listening! What should we play or search?"],
    },
    "smalltalk_thanks": {
        "inputs": [
            "thanks", "thank you", "thank you so much", "shukriya", "dhanyawad",
            "thx", "awesome", "nice job", "great",
        ],
        "action": None,
        "replies": ["You're welcome! Let me know if you want another song or vibe."],
    },
    "auto_fix": {
        "inputs": [
            "auto fix", "fix app", "repair", "fix audio", "audio not playing", "song stuck",
            "fix download", "retry downloads", "download failed", "fix sync", "playlists not showing",
            "fix lyrics", "reload home", "home not loading", "fix mic", "fix wake word",
        ],
        "action": {"type": "auto_fix"},
        "replies": ["Running OpenTune Auto-Fix: resetting stream, retrying downloads, and refreshing feeds!"],
    },
}

FILLERS_PREFIX = [
    "", "please ", "pls ", "hey ", "hi ", "ok ", "okay ", "bhai ", "yaar ", "bro ",
    "can you ", "could you ", "would you ", "just ", "zara ", "abhi ", "ek baar ",
    "hey opentune ", "ok opentune ", "alexa ", "assistant ",
]
FILLERS_SUFFIX = [
    "", " please", " pls", " now", " right now", " yaar", " bhai", " bro",
    " for me", " quickly", " jaldi", " zara", " abhi", " kar do", " karo",
]

PHONETIC_SWAPS = [
    ("aa", "a"), ("ee", "i"), ("oo", "u"), ("sh", "s"), ("bh", "b"),
    ("kh", "k"), ("gh", "g"), ("karo", "kro"), ("chalao", "chlao"),
    ("bajao", "bjao"), ("gaana", "gana"), ("awaaz", "awaz"),
]

SONGS = [
    ("Chaleya", "Arijit Singh"),
    ("295", "Sidhu Moose Wala"),
    ("Brown Rang", "Yo Yo Honey Singh"),
    ("Blue Eyes", "Yo Yo Honey Singh"),
    ("Pehli Dafa", "Atif Aslam"),
    ("Kesariya", "Arijit Singh"),
    ("Blinding Lights", "The Weeknd"),
    ("So High", "Sidhu Moose Wala"),
    ("Apna Bana Le", "Arijit Singh"),
    ("Kabootar", "Renuka Panwar"),
    ("Hulara", "J Star"),
    ("2 Many Girls", "Fazilpuria"),
    ("Dope Shope", "Yo Yo Honey Singh"),
    ("Angreji Beat", "Yo Yo Honey Singh"),
    ("Tum Hi Ho", "Arijit Singh"),
    ("Starboy", "The Weeknd"),
    ("Shape of You", "Ed Sheeran"),
    ("Believer", "Imagine Dragons"),
    ("Levitating", "Dua Lipa"),
    ("Lover", "Diljit Dosanjh"),
    ("Softly", "Karan Aujla"),
    ("Tauba Tauba", "Karan Aujla"),
    ("Heeriye", "Arijit Singh"),
    ("Satranga", "Arijit Singh"),
    ("Jhoome Jo Pathaan", "Arijit Singh"),
    ("O Mahi", "Arijit Singh"),
    ("Kala Chashma", "Badshah"),
    ("Mercy", "Badshah"),
    ("Genda Phool", "Badshah"),
    ("52 Gaj Ka Daman", "Renuka Panwar"),
]

WEB_TOPICS = [
    "weather today", "weather in delhi", "weather in mumbai", "elon musk",
    "virat kohli", "artificial intelligence", "quantum computing", "bitcoin price",
    "taj mahal", "cricket world cup", "python programming", "machine learning",
    "arijit singh", "sidhu moose wala", "capital of india", "speed of light",
    "latest tech news", "how airplanes fly", "solar system", "black hole",
]

def random_typo(text):
    words = text.split()
    if not words:
        return text
    r = random.random()
    if r < 0.25:
        idx = random.randrange(len(words))
        w = words[idx]
        if len(w) >= 4 and w.isascii() and w.isalpha():
            pos = random.randrange(len(w) - 1)
            words[idx] = w[:pos] + w[pos + 1] + w[pos] + w[pos + 2:]
    elif r < 0.42:
        joined = " ".join(words)
        a, b = random.choice(PHONETIC_SWAPS)
        if a in joined:
            return joined.replace(a, b, 1)
    return " ".join(words)

def stream_dataset(out_dir, target_total=1_000_000):
    train_path = os.path.join(out_dir, "opentune_train.jsonl")
    eval_path = os.path.join(out_dir, "opentune_eval.jsonl")

    # Build deterministic pool of clean base combinations first, then scale with randomized fillers/typos/phonetics
    intent_entries = list(INTENT_TEMPLATES.items())
    song_play_inputs = []
    song_search_inputs = []
    for title, artist in SONGS:
        song_play_inputs.extend([
            f"play {title}", f"play {title} by {artist}", f"listen to {title}",
            f"{title} chalao", f"{title} bajao", f"{title} lagao", f"sunao {title}",
        ])
        song_search_inputs.extend([
            f"search song {title}", f"find song {title} {artist}",
            f"search for {title}", f"{title} dhundo", f"{title} khojo",
        ])

    web_inputs = []
    for topic in WEB_TOPICS:
        web_inputs.extend([
            f"search internet for {topic}", f"search google for {topic}",
            f"who is {topic}", f"what is {topic}", f"tell me about {topic}",
            f"internet pe search karo {topic}", f"google pe dhundo {topic}",
        ])

    INTENT_TEMPLATES["web_search"]["inputs"].extend(web_inputs)
    all_pools = list(INTENT_TEMPLATES.items()) + [
        ("play_song", {"inputs": song_play_inputs}),
        ("song_search", {"inputs": song_search_inputs}),
    ]

    # Flatten weighted slots so every intent gets balanced 1M+ coverage
    weighted_sources = []
    for intent, spec in all_pools:
        for base in spec["inputs"]:
            weighted_sources.append((intent, base))

    per_source = max(1, target_total // len(weighted_sources))
    train_count = 0
    eval_count = 0

    with open(train_path, "w", encoding="utf-8", buffering=1024 * 1024) as f_train, \
         open(eval_path, "w", encoding="utf-8", buffering=1024 * 1024) as f_eval:
        for intent, base in weighted_sources:
            for i in range(per_source):
                p = random.choice(FILLERS_PREFIX)
                s = random.choice(FILLERS_SUFFIX)
                text = random_typo(f"{p}{base}{s}".strip())
                line = json.dumps({"intent": intent, "user": text}, ensure_ascii=False) + "\n"
                if (i % 7) == 0:
                    f_eval.write(line)
                    eval_count += 1
                else:
                    f_train.write(line)
                    train_count += 1

    return train_count, eval_count

if __name__ == "__main__":
    out_dir = os.path.dirname(os.path.abspath(__file__))
    train_count, eval_count = stream_dataset(out_dir, target_total=1_050_000)
    print(f"Generated {train_count:,} train + {eval_count:,} eval = {train_count + eval_count:,} total examples across {len(INTENT_TEMPLATES) + 1} intents.")
