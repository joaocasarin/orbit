# Moons

A moon is one tool inside Orbit. It has its own Xcode project, its own repository and its own releases. Orbit knows it only through a contract: a few values, an icon and one class.

| Read | To |
|---|---|
| [The moon contract](contract.md) | See what a moon must give Orbit, what it gets back, and how the contract can change |
| [Build a moon](build-a-moon.md) | Write one from zero, try it in Orbit and release it |
| [Your own Orbit](own-orbit.md) | Run your moons in an Orbit that trusts your key and your catalog |
| [OrbitKit](orbitkit.md) | See the plan for sharing the contract as a dependency, so that moons stop copying it |

For the other side, how Orbit loads and controls moons, see [Running moons](../how-it-works/running-moons.md).

[Prism](https://github.com/joaocasarin/prism) is a real moon to read along with these. Orbit's repository also has two small ones: [`Counter`](../../Samples/Counter/CounterMoon.swift), which saves a number, and [`Trouble`](../../Samples/Trouble/TroubleMoon.swift), which breaks on purpose.
