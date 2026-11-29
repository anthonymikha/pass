# PASS

Performance Analytics and Sports Solutions: players book courts at clubs, coaches train players and teams, the money owed for each session is recorded and ticked off at the court, and players log how hard they trained and how they recover.

## People

**Coach**:
A person who offers training and may charge a coach fee for it.

**Shadow player**:
A player with no account of their own, created and looked after by a coach (typically a child). Never signs in.
_Avoid_: managed player, dummy user

**Team coach**:
The coach currently in charge of a team. Only the team coach may follow the team's members.
_Avoid_: team owner, team manager

**Team creator**:
The coach who created a team. A historical fact only: it gives no rights once that coach is no longer the team coach.
_Avoid_: owner

**Hand-over**:
Passing a team, with its team training that has not started yet, from one team coach to another.
_Avoid_: transfer, change of owner

**Bump**:
A one-tap nudge to a friend, "Bump! Want to play?", sent as a message in your direct chat. Named after the Bump app.
_Avoid_: poke, nudge, ping

**Free together**:
The times in the next 7 days, between 07:00 and 23:00, when you and a friend are both free (AVL-26).

**Play group**:
Friends who play together, run by the person who created it.

**Team**:
A coached group of players, run by its team coach.

**Group manager**:
Whoever runs a group: the creator of a play group, or the team coach of a team.
_Avoid_: owner, admin

**Deleted user**:
An account its owner deleted: deactivated, personal data scrubbed, kept only so sessions, payments and messages others share still make sense. Shown as "Deleted user".
_Avoid_: removed user

**Deactivated account**:
An account a platform admin switched off. Nothing is removed and it can be switched back on. Not the same as a deleted user.

**Coach's players**:
The players a coach may follow: those with an accepted coaching link to the coach, members of teams the coach currently coaches, and the shadow players the coach looks after.

**Coach rate**:
What a coach asks per hour of training, shown on their profile. A guide only: the coach fee of each session is set when the coach confirms it.

## Clubs

**Club owner**:
The person who created a club. Sets up its courts, prices, amenities and rentables, and sees its bookings.
_Avoid_: manager, court manager (a manager runs a play group or team)

**Club staff**:
People the club owner adds to help day to day: they see the club's bookings and handle rentals, but change no setup.
_Avoid_: manager, employee

**Club side**:
The club owner and the club staff together.

**Amenity**:
Something a club offers free with a booking, for one court or all of them: balls, showers, parking.
_Avoid_: facility, feature

**Rentable**:
An item a booker may rent with a booking for a price set by the club owner, subject to the club side's approval.
_Avoid_: add-on, extra

## Sessions

**Session**:
One reserved block of time to play or to train, on a club's court or, for training, at the coach's own venue.

**Booker**:
The person who reserved a session. The booker chooses how each of its fees is paid.

**Session coach**:
The coach running a training session.

**Participant**:
A person on a session's list, whether invited, accepted or declined.

**Attendee**:
An accepted participant who checked in to the session, or was checked in by the booker, the session coach or the club. Only attendees pay a share of a split fee.
_Avoid_: accepted participant (when talking about who pays)

**No-show**:
An accepted participant who did not check in. A no-show owes no share of a split fee.

## Money

**Court fee**:
What the club is owed for a session: the court price, less any reduction, plus approved rentals.

**Coach fee**:
What the session coach charges for a training session.

**Paid in full**:
A fee owed entirely by one person.

**Split**:
A fee divided into equal shares among a session's attendees, never including the session coach.
_Avoid_: shared, divided

**Billing**:
Turning a finished session's fees into payments, once check-in has closed.

**Waive**:
The payee giving up a payment it is owed, typically from someone who did not attend.
_Avoid_: cancel, forgive, refund

**Payment**:
What one person owes for one session to one payee (a club or a coach).
_Avoid_: invoice, bill

**Declared paid**:
The payer's tick on a payment: "I paid". A claim only; the payment stays due until it is received.
_Avoid_: confirmed, settled

**Received**:
The payee's tick on a payment: the money arrived. Only a received payment is **paid**, counts as revenue and carries a platform fee owed.
_Avoid_: confirmed, settled (settled is the platform's cut, done in the admin)

## Referrals

**Referral code**:
A short code each person has, one for life, which they share to bring new people to PASS. Everyone they bring in carries the same code.
_Avoid_: invite code, promo code (an invite asks a friend to a session)

**Referrer**:
The person whose referral code a new account carries.

**Referred user**:
A new account that signed up with someone's referral code, either typed in or matched from an email invite.
_Avoid_: invitee (an invitee is asked to a session)

**Referral reward**:
The points both the referrer and the referred user get once the referred user has attended their first session.

**Points**:
What a referral reward pays out. Spent for money off at a points club.
_Avoid_: credit, coins

**Points club**:
A club that has a points deal with PASS and wears the badge saying points can be spent there.

**Points deal**:
What a points club agreed with PASS: how much of each points discount PASS covers and how much the club absorbs. Different for every club.
