-- The outfitter at Base Camp: lighter versions of the gear you already
-- get free at the depot, paid for in rupees earned by working for the
-- expedition. Everything you need to summit stays free. These only make
-- your pack lighter, and on a mountain every kilogram costs oxygen.
-- (Weights are close to real kit: composite cylinders, titanium axes,
-- single-wall tents.)

export type Upgrade = {
	Id: string,
	Name: string,
	Text: string,
	Price: number,
	Item: string, -- Items key it lightens ("Boots" for the boots)
	Kg: number, -- new weight of one
	Icon: string, -- short drawing hint for the shop card
	Forecast: boolean?, -- the radio: shows the coming weather on the HUD
}

local Outfitter = {}

Outfitter.List = {
	{ Id = "LightAxe", Name = "Titanium ice axe", Text = "Same pick, half the weight.", Price = 300, Item = "IceAxe", Kg = 0.35, Icon = "Axe" },
	{ Id = "Radio", Name = "Weather radio", Text = "Hear the Base Camp forecast anywhere on the mountain: the next weather and when it comes.", Price = 400, Item = "", Kg = 0, Icon = "Radio", Forecast = true },
	{ Id = "LightBag", Name = "Ultralight sleeping bag", Text = "Goose down, rated to -40 °C.", Price = 500, Item = "SleepingBag", Kg = 1.2, Icon = "Bag" },
	{ Id = "LightTent", Name = "Single-wall tent", Text = "One skin of breathable fabric. Lighter, colder, good enough.", Price = 700, Item = "Tent", Kg = 1.5, Icon = "Tent" },
	{ Id = "LightBoots", Name = "Light 8,000 m boots", Text = "Integrated gaiter, carbon midsole.", Price = 800, Item = "Boots", Kg = 2.3, Icon = "Boot" },
	{ Id = "LightSuit", Name = "Light summit suit", Text = "Less shell, more loft.", Price = 900, Item = "DownSuit", Kg = 1.6, Icon = "Suit" },
	{ Id = "LightO2", Name = "Composite oxygen bottles", Text = "Carbon-wrapped cylinders: a full bottle weighs 2.9 kg instead of 3.9 kg.", Price = 1100, Item = "O2Bottle", Kg = 2.9, Icon = "Bottle" },
} :: { Upgrade }

Outfitter.ById = {} :: { [string]: Upgrade }
for _, u in Outfitter.List do
	Outfitter.ById[u.Id] = u
end

return Outfitter
