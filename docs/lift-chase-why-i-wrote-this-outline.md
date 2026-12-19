# Why I Wrote Lift Chase

# Finding a Way to Lift with My Sons

As a father of twin boys, I'm always looking for things to do individually with each child. We have plenty of activities where we are all togehter, but building relationships one on one is also importent. In the last year, one of my sons has become interested in lifting weights. I've been lifting for about a year myself, so I feel like I barely know what I'm doing. But I know enough to help him get started as long as we're doing it together.

Besides making it fun, my primary concern is making sure we're both doing things safely. I've been watching a lot of YouTube videos and trying to figure out which exercises are safe for his age. So far, we've been sticking to it consistently, and we're both motivated by progressing and continuing to get stronger. 

# Why Tracking Progress Matters to Me

I've come to really value the sense of progression I get from tracking my exercises, the weight I'm lifting, and the reps I'm doing in each set. I've used a bunch of apps for this. For most of the last year, I landed on Hevy. I used it for basic exercise tracking. It has a whole social network component that I never got into or was especially interested in.

Tracking is useful for picking up right where qw left off. If it's been a week since our last arm session, I want to know what weight I used for bicep curls so I don't go back to something that's too easy, or advance too far to something with a higher risk of injury. I also love looking back at graphs of how far we have come over the last year. 

![Lift Chase showing separate training volume lines for each person](../site/assets/screenshots/app-store-05-multi-person-progress.png)

Besides tracking numbers, having an easy timer for rests between sets is something I've come to rely on for pacing the overall workout. 

# The Problem with Tracking Two People

When I started lifting with my son, I could keep tracking my own exercises, but how would I keep track of his? I wanted him to see his progress over time, too, as a source of motivation. He doesn't have an iPhone. He's too young to have his own phone. He could bring pen and paper to the gym, but he didn't seem interested in doing that.

I tried keeping a notes file on my phone for him. I also tried running a separate weightlifting app just for his workouts. I'd be toggling back and forth while also doing the exercises myself. We're doing exactly the same exercises at the same time, with different weights and reps depending on where we each are. What we really needed was one app to track the same set of exercises in parallel and keep track of both of our progressions.

# Building Lift Chase for Our Workouts

I ended up building an app just for this. I've been having a lot of fun vibe coding apps recently and really putting my product manager hat on. I designed an app that did exactly what I wanted and called it Lift Chase. I've already put it in the App Store in case other folks want to try it.

This weight lifting app is a very specific use case. You can use it in single-player mode, but the reason it exists is to track strength exercises with more than one person at the same time. I've lifted with my other son, too, and sometimes all three of us workout at the same time. For any given workout, you can log for one to three people at once, with each person's stats kept separately.

![Lift Chase active workout showing Dad and Mia logging a kettlebell exercise side by side](../site/assets/screenshots/app-store-03-parent-child-workout.png)

Side note: I've been creating enough custom apps on my phone — six and counting — that naming them is surpisingly difficult. The solution I've come up with is to name them all going forward "Something Chase" as a way of making them both unique and easy to remember/distinguish. The first word of the name can then be very generic. I'm hoping this will also let me side-step any copyright issues, given that I'm using my own actual name in the titles.

# Designing One Screen for One to Three People

How do you show everything needed to log one exercise for three people on one screen? I landed on a responsive multi-column view with one column per active person in the current exercise. You can quickly toggle extra people on and off. Fitting everything on the screen with usable tap targets was a challenge.

I also wanted to minimize the number of clicks in the main use case. For example, you can optionally complete a set for everyone in the workout at the same time. I'm pretty happy with where I landed.

# Exercise Data and Images

The exercise data and form images in Lift Chase come from the open-source [Free Exercise DB](https://github.com/yuhonas/free-exercise-db) project. The project distributes the dataset under the [Unlicense](https://github.com/yuhonas/free-exercise-db/blob/b0eed061e1c832b3ed815fbaa4b45b3cdc14df49/LICENSE.md). I use a compact version of the data and resized images so the catalog can stay on the phone and work offline. Thanks to the people who put that resource together.

# What I Left Out

Like most of the apps I build, I don't want people to have to create an account. I want them to be able to start using the app immediately. For a gym app in particular, I don't want to assume anyone has a good internet connection, whether that's Wi-Fi or cellular. At my gym, cell reception is poor and the Wi-Fi isn't reliable either. The app does log analytics to my private servers, but there's no network round trip that has to succeed for you to use its functionality.

I've also left out the social networking side of fitness apps. I can see how social features could help the app spread, and I understand they're important to some people. For me, they distract from the main job of the exercise tracker. They also add a lot of complexity to the implementation, and especially to the interface and how the app is presented. That's something I've left out for now.

# What Surprised Me About Building It

I kept running into performance regressions, especially with smooth scrolling on the active workout screen. Sometimes just scrolling up and down with my thumb or tapping the button to move to the next exercise would lag. It clearly wasn't running at 60 frames per second.

It was relatively hard to debug. The causes tended to be things like updating the data model constantly as the exercise timer ticked down. Sometimes there were so many controls on the screen that they seemed to be getting repainted every time instead of being cached properly.

The trick was getting the AI agent to reproduce the issue in a way it could understand. It struggled to capture useful performance metrics in the local simulator, so I deployed a developer-only feature to my physical phone. It temporarily records performance stats and uploads debug information. I put the agent in a loop where it could keep iterating on that information. Eventually I had a guardrail and a skill to help prevent the same regressions with every build release.

I've had the same experience with my other apps. Once you give the agent a reliable way to reproduce the problem, much like you would with a human engineer, fixing it can get really quick.

# What's Next for Apple Watch

I'm working on Apple Watch integration. My son doesn't have an iPhone, but he does have an Apple Watch. I'm looking at ways to share workout data within an Apple family. Ideally, he could see his current exercise, reps, and sets, and maybe a cooldown timer on his watch. That way, we'd both be looking at the same information.

# An App I Built for Myself

I don't know how much traction to expect because it's such a niche use case. One of the first App Store reviews said it seemed like a good idea, but the reviewer just wanted to use it in single-player mode. I thought that was pretty funny. I need to think about whether defaulting to multiple people is the right first-time experience.

For now, I'm planning to leave it in the store. It's free, with an optional tipping mechanism for anyone who wants to leave a token of appreciation. I certainly don't expect people to tip.

This is one of the apps I built and will keep maintaining simply because I want to use it regularly. We've used it for a few months while I've been building it and have logged 135 exercises already. I plan to keep using it.

# If You Want to Try It

If you like it, let me know. You can log feature requests right in the app. They'll go into GitHub, and I'll take a look.
