// message is Bevy's `examples/ecs/message.rs`: systems that write, change
// and read messages.
//
// Changes from Bevy:
// - Time advances a fixed 1/60 s per frame (`TimeUpdateStrategy`), so every
//   run prints the same; Bevy's uses the wall clock.
// - Bevy's runs forever; the port exits after 200 frames (a little over
//   three seconds of game time, so three damage ticks).
// - Systems are structs with a `run()` method; their fields are the system
//   params (Bevy's function arguments).
import time
import volery
import volery.app
import volery.ecs
import volery.log as vlog
import volery.time as vtime

const log = vlog.target('message')

// In order to send or receive messages first you must define them
// This message should be sent when something attempts to deal damage to
// another entity.
struct DealDamage {
mut:
	amount int
}

// This message should be sent when an entity receives damage.
struct DamageReceived {}

// This message should be sent when an entity blocks damage with armor.
struct ArmorBlockedDamage {}

// This resource represents a timer used to determine when to deal damage.
// By default it repeats once per second (its `from_world` is Bevy's
// `Default`).
struct DamageTimer {
mut:
	timer vtime.Timer
}

fn (mut d DamageTimer) from_world(mut _ ecs.World) {
	d.timer = vtime.timer_from_seconds(1.0, .repeating)
}

// Next we define systems that send, mutate, and receive messages
// This system reads 'DamageTimer', updates it, then sends a 'DealDamage'
// message if the timer has finished.
//
// Messages are sent using a 'MessageWriter[T]' by calling 'write' or
// 'write_default'. The 'write_default' method will send the message with
// its zero value.
struct DealDamageOverTime {
mut:
	time               ecs.Res[vtime.Time[vtime.Empty]]
	state              ecs.ResMut[DamageTimer]
	deal_damage_writer ecs.MessageWriter[DealDamage]
}

fn (mut s DealDamageOverTime) run() ! {
	mut state := s.state.get_mut()
	if state.timer.tick(s.time.get().delta()).is_finished() {
		// Messages can be sent with 'write' and constructed just like any
		// other object.
		s.deal_damage_writer.write(DealDamage{
			amount: 10
		})
	}
}

// This system both reads and writes `DealDamage` messages.
//
// Trying to do this with a `MessageReader` and a `MessageWriter` will fail
// with conflicts, since they both use the same underlying resource.
// Instead, you may use a `MessageMutator`, which allows both reading and
// writing.
struct ApplyExtraDamage {
mut:
	dmg_messages ecs.MessageMutator[DealDamage]
}

fn (mut s ApplyExtraDamage) run() ! {
	mut extra := []DealDamage{}
	for message in s.dmg_messages.read() {
		if message.amount >= 10 {
			extra << DealDamage{
				amount: message.amount / 10
			}
		}
	}
	// Note that this system will read messages it wrote itself!
	// These are written after the `read()`, so they will be read the next
	// time it runs.
	for message in extra {
		s.dmg_messages.write(message)
	}
}

// This system mutates the 'DealDamage' messages to apply some armor value.
// It also sends an 'ArmorBlockedDamage' message if the value of 'DealDamage'
// is zero.
//
// Messages are mutated using a 'MessageMutator[T]' by calling 'read'. This
// returns pointers to all the messages that this system has not read yet.
// Note, you can have multiple 'MessageReader', 'MessageWriter', and
// 'MessageMutator' in a given system, as long as the types (T) are
// different.
struct ApplyArmorToDamage {
mut:
	dmg_messages   ecs.MessageMutator[DealDamage]
	armor_messages ecs.MessageWriter[ArmorBlockedDamage]
}

fn (mut s ApplyArmorToDamage) run() ! {
	for mut message in s.dmg_messages.read() {
		message.amount -= 1
		if message.amount <= 0 {
			// Zero-sized messages can also be sent with 'write'
			s.armor_messages.write(ArmorBlockedDamage{})
		}
	}
}

// This system reads 'DealDamage' messages and sends 'DamageReceived' if the
// amount is non-zero.
//
// Messages are read using a 'MessageReader[T]' by calling 'read'. This
// returns all the messages that this system has not read yet; the reader is
// a field of the system struct, so it remembers what it has read. Again,
// note you can have multiple 'MessageReader', 'MessageWriter', and
// 'MessageMutator' in a given system, as long as the types (T) are
// different.
struct ApplyDamageToHealth {
mut:
	deal_damage_reader      ecs.MessageReader[DealDamage]
	damaged_received_writer ecs.MessageWriter[DamageReceived]
}

fn (mut s ApplyDamageToHealth) run() ! {
	for deal_damage in s.deal_damage_reader.read() {
		log.info('Applying ${deal_damage.amount} damage')
		if deal_damage.amount > 0 {
			// Messages can be written with their zero value with
			// 'write_default'
			s.damaged_received_writer.write_default()
		}
	}
}

// Finally these two systems read 'DamageReceived' messages.
//
// The first system will play a sound.
// The second system will spawn a particle effect.
//
// As before, messages are read using a 'MessageReader' by calling 'read'.
// This returns all the messages that this system has not read yet.
struct PlayDamageReceivedSound {
mut:
	damage_received_reader ecs.MessageReader[DamageReceived]
}

fn (mut s PlayDamageReceivedSound) run() ! {
	for _ in s.damage_received_reader.read() {
		log.info('Playing a sound.')
	}
}

// Note that both systems receive the same 'DamageReceived' messages. Any
// number of systems can receive the same message type.
struct PlayDamageReceivedParticleEffect {
mut:
	damage_received_reader ecs.MessageReader[DamageReceived]
}

fn (mut s PlayDamageReceivedParticleEffect) run() ! {
	for _ in s.damage_received_reader.read() {
		log.info('Playing particle effect.')
	}
}

struct ExitAfter {
mut:
	frames int
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s ExitAfter) run() ! {
	s.frames++
	if s.frames == 200 {
		s.exits.write(app.AppExit.success())
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_message[
	// Messages must be added to the app before they can be used using the
	// 'add_message' method
	DealDamage]()
		.add_message[ArmorBlockedDamage]()
		.add_message[DamageReceived]()
		.init_resource[DamageTimer]()
		.add_systems(
		// As always we must add our systems to the apps schedule.
		// Here we add our systems to the schedule using 'chain()' so that they
		// run in order. This ensures that 'ApplyArmorToDamage' runs before
		// 'ApplyDamageToHealth'. It also ensures that 'MessageWriters' are used
		// before the associated 'MessageReaders'
		app.update, ecs.chain([
			ecs.system(DealDamageOverTime{}),
			ecs.system(ApplyExtraDamage{}),
			ecs.system(ApplyArmorToDamage{}),
			ecs.system(ApplyDamageToHealth{}),
		]))
		.add_systems(
		// These two systems are not guaranteed to run in order, nor are they
		// guaranteed to run after the above chain. This means they may have a
		// one frame delay in processing messages compared to the above chain.
		// In some instances this is fine. In other cases it can be an issue.
		app.update, ecs.system(PlayDamageReceivedSound{}), ecs.system(PlayDamageReceivedParticleEffect{}))
		.insert_resource(
		// Not in Bevy: fixed time steps and a frame limit, for the same output
		// on every run.
		vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.add_systems(app.last, ecs.system(ExitAfter{}))
		.run()
}
