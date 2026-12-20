# Renders every piece of Climb's gear as a manga-style icon: cel shading in
# two or three tones and bold ink outlines (Freestyle), transparent PNG.
import bpy, math, os, sys, mathutils
from mathutils import Vector, Euler

# Run: python -m pip install bpy  then  python tools/blender/icons.py [-- Name ...]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'icons', '')
ONLY = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = 512
    sc.render.film_transparent = True
    sc.render.use_freestyle = True
    sc.render.line_thickness_mode = 'ABSOLUTE'
    sc.render.line_thickness = 2.2
    vl = sc.view_layers[0]
    fs = vl.freestyle_settings
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new('ink')
    ls.select_by_visibility = True
    ls.select_by_edge_types = True
    ls.select_silhouette = True
    ls.select_border = True
    ls.select_crease = True
    ls.select_external_contour = True
    fs.crease_angle = math.radians(120)
    if ls.linestyle is None:
        ls.linestyle = bpy.data.linestyles.new('ink')
    ls.linestyle.color = (0.004, 0.003, 0.005)
    ls.linestyle.thickness = 2.2
    sc.view_settings.view_transform = 'Standard'
    sc.world = bpy.data.worlds.new('w')
    sc.world.color = (1, 1, 1)
    return sc

MATS = {}
def mat(name, rgb):
    key = (name, rgb)
    if key in MATS: return MATS[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes): nt.nodes.remove(n)
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    dif = nt.nodes.new('ShaderNodeBsdfDiffuse')
    s2r = nt.nodes.new('ShaderNodeShaderToRGB')
    ramp = nt.nodes.new('ShaderNodeValToRGB')
    r, g, b = [c / 255 for c in rgb]
    lin = lambda c: c ** 2.2
    base = (lin(r), lin(g), lin(b), 1)
    dark = tuple([lin(c * 0.55) for c in (r, g, b)] + [1])
    hi = tuple([lin(min(1, c * 1.18 + 0.08)) for c in (r, g, b)] + [1])
    cr = ramp.color_ramp
    cr.interpolation = 'CONSTANT'
    cr.elements[0].position = 0.0; cr.elements[0].color = dark
    cr.elements[1].position = 0.1; cr.elements[1].color = base
    e = cr.elements.new(0.62); e.color = hi
    nt.links.new(dif.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs[0], ramp.inputs[0])
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(ramp.outputs[0], em.inputs[0])
    nt.links.new(em.outputs[0], out.inputs[0])
    MATS[key] = m
    return m

def put(obj, m, bevel=0.0, smooth=False, sub=0):
    obj.data.materials.append(m)
    if bevel:
        bm = obj.modifiers.new('b', 'BEVEL'); bm.width = bevel; bm.segments = 3
    if sub:
        s = obj.modifiers.new('s', 'SUBSURF'); s.levels = sub; s.render_levels = sub
    if smooth:
        for p in obj.data.polygons: p.use_smooth = True
    return obj

def box(size, loc, rot=(0,0,0), rgb=(200,200,200), bevel=0.04, name='m'):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object; o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return put(o, mat(name, rgb), bevel=bevel)

def cyl(r, depth, loc, rot=(0,0,0), rgb=(200,200,200), verts=32, bevel=0.03, name='m'):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    return put(bpy.context.object, mat(name, rgb), bevel=bevel, smooth=True)

def sphere(scale, loc, rgb, rot=(0,0,0), name='m'):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=loc, rotation=rot, segments=32, ring_count=16)
    o = bpy.context.object; o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return put(o, mat(name, rgb), smooth=True)

def torus(R, r, loc, rot=(0,0,0), rgb=(200,200,200), name='m'):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot, major_segments=40, minor_segments=12)
    return put(bpy.context.object, mat(name, rgb), smooth=True)

def tube(points, r, rgb, name='m', cyclic=False):
    cu = bpy.data.curves.new('c', 'CURVE'); cu.dimensions = '3D'
    sp = cu.splines.new('BEZIER'); sp.bezier_points.add(len(points) - 1)
    for bp, p in zip(sp.bezier_points, points):
        bp.co = p; bp.handle_left_type = bp.handle_right_type = 'AUTO'
    sp.use_cyclic_u = cyclic
    cu.bevel_depth = r; cu.bevel_resolution = 4
    o = bpy.data.objects.new('tube', cu); bpy.context.collection.objects.link(o)
    o.data.materials.append(mat(name, rgb))
    return o

METAL = (186, 190, 198); DARK = (44, 42, 50); ORANGE = (236, 110, 30)
RED = (206, 44, 40); YELLOW = (244, 190, 32); BLUE = (40, 86, 176); WHITE = (244, 244, 240)

def m_O2Bottle():
    cyl(0.42, 2.6, (0,0,0), rgb=ORANGE)
    sphere((0.42,0.42,0.3), (0,0,1.3), ORANGE)
    cyl(0.16, 0.35, (0,0,1.65), rgb=METAL)
    cyl(0.26, 0.12, (0,0,1.86), rgb=DARK)
    box((0.5,0.14,0.14), (0.25,0,1.7), rgb=DARK)
    sphere((0.13,0.13,0.13), (0.52,0,1.7), (220,40,40))
    cyl(0.425, 0.25, (0,0,-0.6), rgb=DARK)
    cyl(0.425, 0.08, (0,0,0.5), rgb=WHITE)
    return (35, 0, 20)

def m_DownSuit():
    c = YELLOW; d = DARK
    box((1.5,0.85,1.7), (0,0,0.6), rgb=c, bevel=0.25)
    for k in range(4):
        box((1.54,0.88,0.06), (0,0,0.0+k*0.42), rgb=(214,160,20), bevel=0.02)
    sphere((0.55,0.5,0.5), (0,0.05,1.75), c)
    sphere((0.38,0.3,0.36), (0,-0.25,1.72), (40,40,46))
    for s in (-1,1):
        box((0.48,0.7,1.6), (s*1.0,0,0.55), (0, s*0.18, 0), rgb=c, bevel=0.2)
        box((0.6,0.78,1.7), (s*0.38,0,-1.05), rgb=d, bevel=0.2)
        box((0.66,1.0,0.3), (s*0.38,-0.12,-1.95), rgb=(30,30,34), bevel=0.08)
    box((0.06,0.9,1.6), (0,-0.0,0.6), rgb=d, bevel=0.0)
    return (10, 0, 25)

def m_Boots():
    c = YELLOW
    box((0.9,0.95,1.5), (0,0,0.3), rgb=c, bevel=0.2)
    box((0.92,1.7,0.6), (0,-0.4,-0.4), rgb=c, bevel=0.22)
    box((1.0,1.85,0.22), (0,-0.42,-0.8), rgb=DARK, bevel=0.06)
    box((0.95,1.0,0.2), (0,0,1.0), rgb=DARK, bevel=0.06)
    for k in range(4):
        box((0.94,0.05,0.05), (0,-0.48,0.0+k*0.22), rgb=DARK, bevel=0)
    return (15, 0, 40)

def axe(x, lean, shaft_rgb, curved=False):
    rot = (0, lean, 0)
    R = Euler(rot).to_matrix()
    def at(v): return Vector((x,0,0)) + R @ Vector(v)
    if curved:
        tube([at((0,0,-1.6)), at((0.05,0,-0.4)), at((-0.15,0,0.6)), at((0,0,1.5))], 0.1, shaft_rgb)
    else:
        cyl(0.1, 3.2, at((0,0,0)), rot, rgb=shaft_rgb, verts=16)
    tube([at((0,0,1.55)), at((0.6,0,1.45)), at((1.15,0,1.15))], 0.06, METAL)
    box((0.7,0.14,0.2), at((-0.35,0,1.55)), rot, rgb=METAL, bevel=0.02)
    box((0.22,0.22,0.3), at((0,0,1.55)), rot, rgb=DARK, bevel=0.03)
    cyl(0.07, 0.35, at((0,0,-1.75)), rot, rgb=METAL, verts=12)

def m_IceAxe():
    axe(0, 0.0, BLUE)
    tube([Vector((0,0,-0.7)), Vector((0.35,0,-1.0)), Vector((0,0,-1.3))], 0.035, RED)
    return (10, 0, 30)

def m_Tools():
    for s_, x in ((-1, -0.75), (1, 0.75)):
        rot = (0, 0.18, 0)
        R = Euler(rot).to_matrix()
        def at(v, x=x, R=R): return Vector((x,0,0)) + R @ Vector(v)
        tube([at((0,0,-1.6)), at((0.12,0,-0.6)), at((-0.18,0,0.5)), at((0,0,1.5))], 0.11, (70,74,84))
        cyl(0.16, 0.7, at((0,0,-1.25)), rot, rgb=YELLOW, verts=16)          # grip
        box((0.4,0.16,0.12), at((0.05,0,-1.6)), rot, rgb=DARK, bevel=0.02)  # pinky rest
        tube([at((0,0,1.55)), at((-0.65,0,1.45)), at((-1.25,0,1.0))], 0.09, METAL)  # pick
        for k in range(4):
            box((0.08,0.1,0.1), at(((-0.45-0.18*k),0,1.33-0.06*k)), rot, rgb=METAL, bevel=0)
        if s_ > 0:
            box((0.34,0.3,0.3), at((0.3,0,1.55)), rot, rgb=DARK, bevel=0.03)   # hammer
        else:
            box((0.5,0.12,0.26), at((0.32,0,1.6)), rot, rgb=METAL, bevel=0.02)  # adze
        box((0.3,0.26,0.36), at((0,0,1.55)), rot, rgb=(200,40,40), bevel=0.04)
    return (10, 0, 10)

def m_Harness():
    torus(1.0, 0.11, (0,0,0.6), (math.radians(90),0,0), rgb=RED)
    for s in (-1,1):
        torus(0.45, 0.09, (s*0.5,0,-0.45), (math.radians(80), s*0.3, 0), rgb=(60,60,70))
    box((0.24,0.15,0.75), (1.25,0,-0.1), rgb=YELLOW, bevel=0.05)   # jumar
    box((0.1,0.1,0.35), (1.25,-0.1,-0.65), rgb=DARK, bevel=0.02)
    torus(0.16, 0.05, (-1.25,0,0.0), (math.radians(90),0,0), rgb=METAL)  # figure-8
    torus(0.26, 0.06, (-1.25,0,-0.45), (math.radians(90),0,0), rgb=METAL)
    torus(0.2, 0.045, (0,-0.1,0.0), (0, math.radians(90), 0), rgb=METAL)   # carabiner
    return (55, 0, 10)

def m_Helmet():
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=40, ring_count=20)
    o = bpy.context.object; o.scale = (1, 1.15, 0.85)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT'); bpy.ops.object.mode_set(mode='OBJECT')
    for v in o.data.vertices:
        v.select = v.co.z < -0.05
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.delete(type='VERT'); bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.transform_apply(scale=True)
    sol = o.modifiers.new('sol', 'SOLIDIFY'); sol.thickness = 0.08
    put(o, mat('h', ORANGE), smooth=True)
    for k in (-1, 0, 1):
        box((0.12, 0.5, 0.08), (k*0.4, -0.2, 0.78), rgb=DARK, bevel=0.02)
    box((0.35, 0.2, 0.18), (0, -1.12, 0.35), rgb=DARK, bevel=0.03)  # lamp
    sphere((0.09,0.05,0.09), (0,-1.23,0.35), (255,240,170))
    tube([Vector((-0.95,0,0)), Vector((-0.7,-0.3,-0.7)), Vector((0,-0.4,-0.95)), Vector((0.7,-0.3,-0.7)), Vector((0.95,0,0))], 0.035, DARK)
    return (20, 0, 25)

def m_Mask():
    bpy.ops.mesh.primitive_cone_add(radius1=0.75, radius2=0.3, depth=0.8, vertices=40, location=(0,0,0), rotation=(math.radians(90),0,0))
    o = bpy.context.object; o.scale = (0.85, 1, 1.15); bpy.ops.object.transform_apply(scale=True, rotation=True)
    put(o, mat('mask', (70,72,82)), bevel=0.08, smooth=True)
    torus(0.62, 0.07, (0,0.4,0), (math.radians(90),0,0), rgb=(40,40,46))
    bpy.context.object.scale = (0.85,1,1.15)
    cyl(0.33, 0.25, (0,-0.5,0), (math.radians(90),0,0), rgb=ORANGE)       # valve
    cyl(0.18, 0.12, (0,-0.66,0), (math.radians(90),0,0), rgb=METAL)
    sphere((0.22,0.22,0.22), (0,-0.1,-0.8), (70,72,82))                     # reservoir bag
    tube([Vector((0,-0.1,-0.95)), Vector((0.2,-0.3,-1.6)), Vector((0.9,-0.2,-2.0)), Vector((1.6,0,-1.8))], 0.09, (110,110,120))
    for s_ in (-1,1):
        tube([Vector((s_*0.62,0.3,0.4)), Vector((s_*0.9,0.9,0.7)), Vector((s_*0.5,1.4,0.9))], 0.045, DARK)
    cyl(0.32, 0.5, (1.7,0,-1.8), (0,math.radians(90),0), rgb=METAL)       # regulator
    cyl(0.25, 0.08, (1.98,0,-1.8), (0,math.radians(90),0), rgb=(200,40,40))
    return (15, 0, 150)

def m_SleepingBag():
    c = RED
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=32, ring_count=16, location=(0,0,0))
    o = bpy.context.object; o.scale = (0.55, 0.42, 1.6); bpy.ops.object.transform_apply(scale=True)
    put(o, mat('bag', c), smooth=True)
    for k in range(-3,4):
        torus(0.55*math.sqrt(max(0.05,1-(k*0.4/1.6)**2))*0.98, 0.025, (0,0,k*0.4), (0,0,0), rgb=(150,30,30))
        bpy.context.object.scale = (1, 0.42/0.55, 1)
    sphere((0.32,0.15,0.28), (0,-0.32,1.15), (40,40,46))
    return (25, 0, 30)

def m_Tent():
    c = ORANGE
    for s in (-1, 1):
        tube([Vector((s*1.3,-0.9,-0.6)), Vector((s*0.6,0,0.75)), Vector((-s*0.5,0.9,0.85)), Vector((-s*1.2,1.5,-0.6))], 0.03, DARK)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, segments=40, ring_count=20)
    o = bpy.context.object; o.scale = (1.4, 1.6, 0.95)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT'); bpy.ops.object.mode_set(mode='OBJECT')
    for v in o.data.vertices: v.select = v.co.z < -0.02
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.delete(type='VERT'); bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.transform_apply(scale=True)
    o.location.z = -0.6
    put(o, mat('tent', c), smooth=True)
    box((0.6, 0.05, 0.6), (0, -1.48, -0.3), (math.radians(-20),0,0), rgb=(40,40,46), bevel=0.02)
    box((3.2,3.6,0.05), (0,0,-0.62), rgb=(120,120,126), bevel=0)
    return (25, 0, 30)

def m_Stove():
    cyl(0.5, 0.6, (0,0,-0.3), rgb=BLUE)
    sphere((0.5,0.5,0.25), (0,0,0.0), BLUE)
    cyl(0.12, 0.25, (0,0,0.25), rgb=METAL)
    cyl(0.4, 0.1, (0,0,0.42), rgb=METAL)
    for a in range(3):
        ang = a*2*math.pi/3
        box((0.06,0.5,0.06), (math.cos(ang)*0.35, math.sin(ang)*0.35, 0.5), (0,0,ang+math.pi/2), rgb=METAL, bevel=0)
    cyl(0.48, 0.7, (0,0,0.95), rgb=(160,164,170))
    tube([Vector((-0.48,0,1.3)), Vector((0,0,1.75)), Vector((0.48,0,1.3))], 0.025, DARK)
    return (25, 0, 25)

def m_Fuel():
    cyl(0.55, 0.65, (0,0,0), rgb=BLUE)
    sphere((0.55,0.55,0.3), (0,0,0.33), BLUE)
    cyl(0.18, 0.18, (0,0,0.66), rgb=METAL)
    cyl(0.56, 0.22, (0,0,-0.05), rgb=YELLOW)
    return (25, 0, 20)

def m_Meal():
    box((1.3,0.3,1.7), (0,0,0), rgb=(196,198,206), bevel=0.12)
    box((1.32,0.31,0.12), (0,0,0.9), rgb=(150,152,160), bevel=0.02)
    box((0.95,0.32,0.75), (0,0,-0.15), rgb=(222,80,40), bevel=0.05)
    sphere((0.22,0.05,0.16), (0,-0.17,-0.15), (250,220,120))
    return (10, 0, 20)

def m_Bar():
    box((1.8,0.25,0.65), (0,0,0), rgb=YELLOW, bevel=0.06)
    box((0.8,0.26,0.66), (0.2,0,0), rgb=(120,60,30), bevel=0.03)
    for s in (-1,1):
        box((0.12,0.2,0.68), (s*0.95,0,0), rgb=(214,160,20), bevel=0.02)
    return (15, 0, 20)

def m_Rope():
    for k in range(5):
        torus(0.9 - k*0.04, 0.085, (0, k*0.12, 0), (math.radians(90), 0, math.radians(k*8)), rgb=BLUE if k % 2 == 0 else YELLOW)
    tube([Vector((0,0.3,0.9)), Vector((0.2,0.35,1.3)), Vector((-0.1,0.4,1.6))], 0.08, BLUE)
    tube([Vector((0,0.3,-0.9)), Vector((0.5,0.25,-1.3)), Vector((1.1,0.2,-1.2))], 0.08, YELLOW)
    return (15, 0, 25)

def m_Crampons():
    for x in (-0.55, 0.55):
        box((0.7,2.2,0.08), (x,0,0), rgb=METAL, bevel=0.03)
        for k in range(5):
            for s in (-1,1):
                bpy.ops.mesh.primitive_cone_add(radius1=0.06, depth=0.4, location=(x+s*0.3, -0.9+k*0.45, -0.22), rotation=(math.pi,0,0), vertices=8)
                put(bpy.context.object, mat('m', METAL))
        bpy.ops.mesh.primitive_cone_add(radius1=0.06, depth=0.45, location=(x, -1.2, -0.08), rotation=(math.radians(-110),0,0), vertices=8)
        put(bpy.context.object, mat('m', METAL))
        tube([Vector((x-0.35,0.9,0.05)), Vector((x,1.1,0.4)), Vector((x+0.35,0.9,0.05))], 0.04, RED)
    return (40, 0, 25)

def m_IceScrew():
    cyl(0.16, 1.8, (0,0,-0.3), rgb=METAL)
    tube([Vector((0.17*math.cos(t*0.9), 0.17*math.sin(t*0.9), -1.1+t*0.07)) for t in range(20)], 0.035, (210,214,220))
    box((0.9,0.15,0.18), (0.25,0,0.65), rgb=RED, bevel=0.04)
    torus(0.16, 0.05, (0.75,0,0.65), (math.radians(90),0,0), rgb=DARK)
    bpy.ops.mesh.primitive_cone_add(radius1=0.16, radius2=0.12, depth=0.15, location=(0,0,-1.27), rotation=(math.pi,0,0), vertices=16)
    put(bpy.context.object, mat('m', METAL))
    return (20, 0, 25)

def m_Picket():
    rot = (0, math.radians(28), 0)
    R = Euler(rot).to_matrix()
    def at(v): return R @ Vector(v)
    box((0.8,0.08,3.2), at((0,0,0)), rot, rgb=METAL, bevel=0.01)
    box((0.08,0.45,3.2), at((-0.36,-0.2,0)), rot, rgb=(160,164,172), bevel=0.01)
    for k in range(6):
        cyl(0.09, 0.1, at((0.1,-0.03,-1.25+k*0.5)), (math.radians(90),0,0), rgb=DARK, verts=16)
    tube([at((0.1,-0.05,1.25)), at((0.7,-0.4,1.0)), at((1.0,-0.3,0.3)), at((0.8,-0.2,-0.2))], 0.05, RED)
    torus(0.18, 0.05, at((0.8,-0.2,-0.35)), (0, math.radians(90), 0), rgb=METAL)
    return (10, 0, 180)

def m_Piton():
    rot = (0, math.radians(-50), 0)
    R = Euler(rot).to_matrix()
    def at(v): return R @ Vector(v)
    bpy.ops.mesh.primitive_cone_add(radius1=0.3, radius2=0.04, depth=2.4, location=at((0,0,-0.5)), vertices=4, rotation=(0,math.radians(-50),math.radians(45)))
    o = bpy.context.object; o.scale = (1, 0.22, 1); bpy.ops.object.transform_apply(scale=True)
    put(o, mat('m', METAL), bevel=0.01)
    box((0.45,0.5,0.35), at((0,0,0.85)), rot, rgb=(150,154,162), bevel=0.03)
    torus(0.38, 0.08, at((0.3,0,1.35)), (0, math.radians(-50), 0), rgb=METAL)
    torus(0.32, 0.06, at((0.75,0.1,1.75)), (math.radians(90), math.radians(-50), 0), rgb=(240,170,30))   # biner clipped
    return (10, 0, 15)

def pills(cap):
    cyl(0.45, 1.1, (0,0,0), rgb=WHITE)
    cyl(0.48, 0.35, (0,0,0.72), rgb=cap)
    cyl(0.455, 0.5, (0,0,-0.05), rgb=(240,230,200))
    box((0.5,0.05,0.12), (0,-0.46,-0.05), rgb=cap, bevel=0.0)
    for k in range(3):
        sphere((0.16,0.08,0.16), (0.8+k*0.36, -0.2, -0.45), cap if k != 1 else WHITE)

def m_Dex():
    pills((200, 40, 40)); return (20, 0, 25)

def m_Nifedipine():
    pills((40, 140, 80)); return (20, 0, 25)

def m_Pack():
    box((1.2,0.8,1.7), (0,0,0), rgb=RED, bevel=0.3)
    box((1.0,0.5,0.45), (0,0.05,1.0), rgb=(170,34,30), bevel=0.15)
    box((0.9,0.3,0.7), (0,-0.5,-0.3), rgb=(170,34,30), bevel=0.12)
    for s in (-1,1):
        tube([Vector((s*0.35,0.42,0.7)), Vector((s*0.4,0.75,0.2)), Vector((s*0.35,0.45,-0.7))], 0.06, DARK)
    axe(0.0, 0.0, BLUE)
    bpy.context.view_layer.update()
    return (15, 0, 160)

def m_Radio():
    box((0.9,0.45,1.4), (0,0,0), rgb=YELLOW, bevel=0.08)
    box((0.7,0.47,0.5), (0,0,0.3), rgb=DARK, bevel=0.03)
    for k in range(3):
        cyl(0.07, 0.1, (-0.22+k*0.22,-0.24,-0.35), (math.radians(90),0,0), rgb=DARK, verts=12)
    cyl(0.035, 1.4, (0.3,0,1.35), rgb=DARK, verts=8)
    sphere((0.06,0.06,0.06), (0.3,0,2.05), DARK)
    return (15, 0, 25)

ALL = ['O2Bottle','DownSuit','Boots','IceAxe','Tools','Harness','Helmet','Mask','SleepingBag','Tent','Stove','Fuel','Meal','Bar','Rope','Crampons','IceScrew','Picket','Piton','Dex','Nifedipine','Pack','Radio']

def frame_camera(sc, view):
    objs = [o for o in sc.objects if o.type in ('MESH','CURVE')]
    bpy.context.view_layer.update()
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    centre = (lo + hi) / 2
    rx, ry, rz = [math.radians(a) for a in view]
    direction = Euler((rx, ry, rz)).to_matrix() @ Vector((0, -1, 0))
    cam_data = bpy.data.cameras.new('cam'); cam_data.type = 'ORTHO'
    cam = bpy.data.objects.new('cam', cam_data); sc.collection.objects.link(cam)
    cam.location = centre - direction * 20
    cam.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    bpy.context.view_layer.update()
    inv = cam.matrix_world.inverted()
    loc = [inv @ p for p in pts]
    w = max(p.x for p in loc) - min(p.x for p in loc)
    h = max(p.y for p in loc) - min(p.y for p in loc)
    cam_data.ortho_scale = max(w, h) * 1.12
    sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = 4.5
    so = bpy.data.objects.new('sun', sun); sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), math.radians(-30), math.radians(-40))

for name in (ONLY or ALL):
    sc = reset()
    MATS.clear()
    view = globals()['m_' + name]()
    frame_camera(sc, view)
    sc.render.filepath = OUT + name + '.png'
    bpy.ops.render.render(write_still=True)
    print('rendered', name)
