"""Original textbook-style equipment. Blender 5.2: blender -b --python tools/build_equipment.py.
SI metres, Blender Z-up -> glTF/Godot Y-up. No PDF images or external textures.
"""
import bpy
import math
import json
from pathlib import Path
from mathutils import Vector

OUTPUT = Path(__file__).resolve().parents[1] / 'assets/models'
OUTPUT.mkdir(parents=True, exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
for data in list(bpy.data.materials):
    bpy.data.materials.remove(data)


def material(name, color, metal=0, roughness=0.45, alpha=1):
    rgb = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)]
    rgb = [c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb]
    m = bpy.data.materials.new(name)
    if bpy.app.version < (5, 0, 0):
        m.use_nodes = True
    p = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if p is None:
        p = m.node_tree.nodes.new('ShaderNodeBsdfPrincipled')
        output = m.node_tree.nodes.new('ShaderNodeOutputMaterial')
        m.node_tree.links.new(p.outputs['BSDF'], output.inputs['Surface'])
    p.inputs['Base Color'].default_value = (*rgb, alpha)
    p.inputs['Metallic'].default_value = metal
    p.inputs['Roughness'].default_value = roughness
    p.inputs['Alpha'].default_value = alpha
    m.diffuse_color = (*rgb, alpha)
    if alpha < 1:
        m.surface_render_method = 'DITHERED'
    return m

M = {
    'base': material('BlueGrey_Plastic', '7C8CA9', roughness=.5),
    'dark': material('Dark_Rubber', '2A3036', roughness=.75),
    'silver': material('Brushed_Metal', 'B5BDC4', .65, .28),
    'red': material('Red_BindingPost', 'BF2721', roughness=.3),
    'gold': material('Gold_BatteryWrap', 'EAC655', .25, .3),
    'copper': material('Copper_Winding', 'AD681F', .68, .32),
    'coil_core': material('Brown_ResistanceCore', '815024', .15, .65),
    'ceramic': material('Ivory_Ceramic', 'DCCCA8', roughness=.72),
    'white': material('WarmWhite_Dial', 'F8F6ED', roughness=.8),
    'green': material('Green_TerminalPanel', '4FA76C', roughness=.55),
    'black': material('Black_Print', '151B20', roughness=.75),
    'handle': material('PaleBlue_Insulator', 'A6BAC9', roughness=.45),
    'glass': material('Clear_BulbGlass', 'BCD7E4', roughness=.12, alpha=.20),
    'tungsten': material('Tungsten_Filament', '6E5947', .6, .5),
}
ROOT = None
KIND = ''
TERMINALS = {}
MANIFEST = {}


def empty(name, at=(0, 0, 0), parent=None):
    o = bpy.data.objects.new(KIND + '__' + name, None)
    bpy.context.collection.objects.link(o)
    o.parent = ROOT if parent is None else parent
    o.location = at
    return o


def finish(o, name, mat, parent=None):
    o.name = KIND + '__' + name
    o.data.materials.append(M[mat])
    o.parent = ROOT if parent is None else parent
    return o


def box(name, size, at, mat, bevel=.001, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod = o.modifiers.new('Soft_Edges', 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
        mod = o.modifiers.new('Weighted_Normals', 'WEIGHTED_NORMAL')
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return o


def cylinder(name, radius, depth, at, mat, axis='z', parent=None, vertices=32):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    if axis == 'x': o.rotation_euler.y = math.pi/2
    if axis == 'y': o.rotation_euler.x = math.pi/2
    for p in o.data.polygons:
        p.use_smooth = len(p.vertices) == 4
    return o


def sphere(name, radius, at, mat, scale=(1, 1, 1), parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=radius, location=at)
    o = finish(bpy.context.object, name, mat, parent)
    o.scale = scale
    for p in o.data.polygons: p.use_smooth = True
    return o


def line(name, a, b, radius, mat, parent=None, vertices=8):
    direction = Vector(b) - Vector(a)
    o = cylinder(name, radius, direction.length, (Vector(a)+Vector(b))/2, mat, parent=parent, vertices=vertices)
    o.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
    return o


def text(name, content, at, size=.01, mat='black', plane='front', parent=None):
    bpy.ops.object.text_add(location=at)
    o = bpy.context.object
    o.data.body = content
    o.data.size = size
    o.data.align_x = 'CENTER'
    o.data.align_y = 'CENTER'
    o.data.resolution_u = 4
    if plane == 'front': o.rotation_euler.x = math.pi/2
    finish(o, name, mat, parent)
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object


def tube(name, points, radius, mat, parent=None):
    curve = bpy.data.curves.new(name, 'CURVE')
    curve.dimensions = '3D'
    curve.resolution_u = 1
    curve.bevel_depth = radius
    curve.bevel_resolution = 1
    spline = curve.splines.new('POLY')
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points): p.co = (*co, 1)
    o = bpy.data.objects.new(KIND+'__'+name, curve)
    bpy.context.collection.objects.link(o)
    finish(o, name, mat, parent)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target='MESH')
    return bpy.context.object


def winding(name, length, radius, z, turns=40, thickness=.0006, parent=None):
    points = []
    for i in range(turns*12+1):
        t = i/(turns*12)
        angle = t*turns*2*math.pi
        points.append((-length/2+t*length, radius*math.cos(angle), z+radius*math.sin(angle)))
    return tube(name, points, thickness, 'copper', parent)


def terminal(key, at, mat='red', axis='z'):
    node = empty('Terminal_'+key, at)
    node['terminal_key'] = key
    node['connection_type'] = 'binding_post'
    cylinder('Post_'+key, .0053, .014, (0, 0, .007), 'silver', parent=node)
    cylinder('Collar_'+key, .009, .003, (0, 0, .002), 'silver', parent=node)
    cylinder('Cap_'+key, .0067, .012, (0, 0, .013), mat, parent=node, vertices=24)
    for i in range(12):
        a = i*math.tau/12
        cylinder('Knurl_'+key, .0005, .010, (.0067*math.cos(a), .0067*math.sin(a), .013), mat, parent=node, vertices=6)
    cylinder('CapTop_'+key, .0025, .0006, (0, 0, .0193), 'silver', parent=node)
    if axis == 'x': node.rotation_euler.y = math.pi/2
    # glTF coordinates of the attachment at the outer cap, relative to the model root.
    point = Vector(at) + (Vector((.0196, 0, 0)) if axis == 'x' else Vector((0, 0, .0196)))
    TERMINALS[key] = [round(point.x, 6), round(point.z, 6), round(-point.y, 6)]


def base(w, d, h=.012):
    box('Base', (w, d, h), (0, 0, h/2), 'base', .003)
    for x in [-w*.38, w*.38]:
        for y in [-d*.34, d*.34]:
            cylinder('Foot', .008, .003, (x, y, .002), 'dark')


def supply():
    base(.235, .085)
    for x in [-.102, .102]:
        box('BatteryBracket', (.008, .043, .034), (x, 0, .025), 'silver')
    for x in [-.049, .049]:
        cylinder('DCell', .025, .093, (x, 0, .040), 'gold', 'x', vertices=48)
        for end in [-1, 1]:
            cylinder('CellRim', .0254, .002, (x+end*.045, 0, .040), 'silver', 'x')
        text('PositiveSign', '+', (x+.027, -.0252, .041), .016, 'red')
        text('CellLabel', '1.5 V', (x-.015, -.0254, .040), .010)
        cylinder('PositiveContact', .006, .005, (x+.048, 0, .040), 'silver', 'x')
    terminal('negative', (-.101, -.029, .013), 'silver')
    terminal('positive', (.101, -.029, .013))
    text('BatteryLabel', 'DC  /  3 V', (0, -.036, .0128), .009, plane='top')


def bulb():
    base(.135, .085)
    cylinder('LampSocket', .026, .030, (0, 0, .027), 'silver', vertices=48)
    cylinder('CeramicInsert', .019, .009, (0, 0, .045), 'ceramic')
    cylinder('ScrewBase', .015, .018, (0, 0, .052), 'silver')
    for z in [.045, .049, .053, .057]:
        cylinder('Thread', .0159, .0015, (0, 0, z), 'silver')
    # Lathe a pear-shaped bulb envelope with a narrow neck and rounded crown.
    profile = [(.013,.058),(.014,.065),(.021,.073),(.029,.084),(.033,.097),(.032,.110),(.026,.121),(.015,.130),(.001,.134)]
    verts, faces = [], []
    count = 48
    for r,z in profile:
        verts += [(r*math.cos(i*math.tau/count), r*math.sin(i*math.tau/count), z) for i in range(count)]
    for j in range(len(profile)-1):
        for i in range(count):
            k=j*count+i; n=j*count+(i+1)%count
            faces.append((k,n,n+count,k+count))
    mesh = bpy.data.meshes.new('BulbEnvelope')
    mesh.from_pydata(verts, [], faces)
    o=bpy.data.objects.new('BulbEnvelope',mesh);bpy.context.collection.objects.link(o)
    finish(o,'GlassEnvelope','glass')
    for p in mesh.polygons:p.use_smooth=True
    modifier = o.modifiers.new('Rounded_Glass_Profile', 'SUBSURF')
    modifier.levels = 2
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    cylinder('GlassStem', .003, .020, (0,0,.072), 'glass')
    for x in [-.009,.009]:
        line('SupportWire',(0,0,.065),(x,0,.098),.00055,'silver')
    points=[(-.01+i*.02/60,.0015*math.cos(i*math.tau/6),.098+.0015*math.sin(i*math.tau/6)) for i in range(61)]
    tube('Filament',points,.00035,'tungsten')
    terminal('left',(-.047,-.006,.013))
    terminal('right',(.047,-.006,.013))


def switch():
    base(.17,.095)
    for x in [-.05,.045]:
        box('ContactBlock',(.012,.026,.036),(x,0,.030),'silver')
        line('ContactSlot',(x,-.014,.049),(x,.014,.049),.0018,'dark')
    pivot=empty('KnifePivot',(-.05,0,.048))
    box('KnifeBlade',(.092,.014,.003),(.046,0,0),'silver',.0006,pivot)
    box('InsulatedGrip',(.027,.025,.019),(.101,0,.003),'handle',.004,pivot)
    pivot.rotation_euler.y=-math.radians(28)
    cylinder('HingePin',.004,.029,(-.05,0,.048),'copper','y')
    terminal('left',(-.065,-.026,.013))
    terminal('right',(.058,-.026,.013))
    text('SwitchLabel','KNIFE SWITCH',(0,-.040,.0128),.007,plane='top')


def resistor():
    # The textbook resistor rests on two metal mounting feet, without a plastic lamp base.
    for x in [-.061,.061]:
        box('MountingFoot',(.016,.055,.006),(x,0,.003),'silver')
        box('EndBracket',(.005,.030,.036),(x,0,.024),'silver')
    cylinder('CeramicCore',.019,.121,(0,0,.035),'coil_core','x')
    winding('ResistanceWire',.11,.0197,.035,38,.001)
    for x in [-.063,.063]:
        cylinder('MetalEnd',.021,.006,(x,0,.035),'silver','x')
    terminal('left',(-.063,0,.052),'silver')
    terminal('right',(.063,0,.052),'silver')
    text('ResistorLabel','10 ohm',(0,-.0205,.035),.008)


def rheostat():
    for x in [-.108,.108]:
        for y in [-.047,.047]:
            box('SplayedFoot',(.016,.015,.012),(x,y,.006),'silver')
        box('EndFrame',(.010,.072,.092),(x,0,.052),'silver')
    cylinder('CeramicCore',.024,.198,(0,0,.048),'coil_core','x')
    winding('ResistanceWire',.186,.0248,.048,58,.0012)
    for x in [-.10,.10]:
        cylinder('EndCap',.027,.006,(x,0,.048),'silver','x')
    cylinder('SliderRail',.005,.234,(0,0,.110),'silver','x')
    slider=empty('Slider',(0,0,.110))
    box('SliderCarriage',(.021,.020,.016),(0,0,.001),'silver',.001,slider)
    box('SliderGrip',(.028,.023,.013),(0,0,.014),'handle',.003,slider)
    box('WiperArm',(.009,.004,.053),(0,-.026,-.020),'silver',.0008,slider)
    box('WiperBridge',(.009,.032,.004),(0,-.012,-.005),'silver',.0008,slider)
    terminal('coil_left',(-.098,-.038,.015))
    terminal('coil_right',(.098,-.038,.015))
    terminal('rail_left',(-.108,.033,.106),'silver')
    terminal('rail_right',(.108,.033,.106),'silver')
    text('RheostatLabel','20 ohm  /  2 A',(0,-.025,.052),.010)


def meter(kind):
    base(.18,.15,.022)
    box('TerminalPanel',(.159,.060,.002),(0,-.042,.0232),'green',.001)
    box('Case',(.176,.057,.155),(0,.023,.135),'base',.006)
    box('DialBezel',(.169,.004,.148),(0,-.007,.135),'silver',.003)
    box('DialFace',(.163,.0015,.141),(0,-.0097,.135),'white',.002)
    centre=Vector((0,-.011,.104))
    # Two engraved concentric scales; zero at left, maximum at right.
    for scale,radius in enumerate([.064,.054]):
        segments=30
        for i in range(segments+1):
            angle=math.radians(150-120*i/segments)
            length=.007 if i%5==0 else .0035
            a=centre+Vector((radius*math.cos(angle),0,radius*math.sin(angle)))
            b=centre+Vector(((radius-length)*math.cos(angle),0,(radius-length)*math.sin(angle)))
            line('Tick',a,b,.0003,'black',vertices=6)
        points=[centre+Vector((radius*math.cos(math.radians(a)),0,radius*math.sin(math.radians(a)))) for a in range(30,151,2)]
        tube('ScaleArc',points,.00025,'black')
    outer=['0','1','2','3'] if kind=='ammeter' else ['0','5','10','15']
    inner=['0','0.2','0.4','0.6'] if kind=='ammeter' else ['0','1','2','3']
    for row,labels,r in [('Outer',outer,.077),('Inner',inner,.041)]:
        for i,value in enumerate(labels):
            a=math.radians(150-i*40)
            text(row+'Number',value,(r*math.cos(a),-.0115,.104+r*math.sin(a)),.0085 if row=='Outer' else .0065)
    text('Unit','A' if kind=='ammeter' else 'V',(0,-.012,.133),.019)
    line('UnitUnderline',(-.006,-.012,.121),(.006,-.012,.121),.0004,'black')
    box('MovingCoilHousing',(.049,.003,.028),(0,-.012,.084),'silver',.002)
    pointer=empty('NeedlePivot',(0,-.015,.104))
    line('Needle',(0,0,0),(-.060,0,.0346),.00065,'black',pointer)
    cylinder('NeedleHub',.004,.002,(0,0,0),'black','y',pointer)
    for x in [-.069,.069]:
        cylinder('DialScrew',.003,.001,(x,-.012,.090),'silver','y')
        line('ScrewSlot',(x-.002,-.0127,.090),(x+.002,-.0127,.090),.0003,'black')
    for key,x,mat in [('common',-.054,'silver'),('low',0,'red'),('high',.054,'red')]:
        terminal(key,(x,-.039,.025),mat)
    labels=['-','0.6','3'] if kind=='ammeter' else ['-','3','15']
    for x,label in zip([-.054,0,.054],labels):
        text('RangeLabel',label,(x,-.0754,.012),.008,'white')
    text('ClassLabel','DC  /  CLASS 2.5',(0,-.011,.066),.0045)


SPECS = {
    'supply':(.235,.085,.067,supply),
    'bulb':(.135,.085,.135,bulb),
    'switch':(.17,.095,.125,switch),
    'resistor':(.165,.074,.074,resistor),
    'rheostat':(.25,.13,.13,rheostat),
    'ammeter':(.18,.15,.214,lambda:meter('ammeter')),
    'voltmeter':(.18,.15,.214,lambda:meter('voltmeter')),
}


def descendants(root):
    return [root]+list(root.children_recursive)


def consolidate(root):
    # Merge static geometry by parent/material. Preserve pivots and terminal groups.
    groups={}
    for o in root.children_recursive:
        if o.type=='MESH':
            groups.setdefault((o.parent.name,o.data.materials[0].name),[]).append(o)
    for (parent,mat),objects in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objects:o.select_set(True)
        bpy.context.view_layer.objects.active=objects[0]
        if len(objects)>1:bpy.ops.object.join()
        objects[0].name=parent+'__'+mat


for KIND,(width,depth,height,builder) in SPECS.items():
    ROOT=bpy.data.objects.new(KIND,None)
    bpy.context.collection.objects.link(ROOT)
    ROOT['units']='metres'
    ROOT['reference']='textbook_1_2_3_pdf'
    TERMINALS={}
    builder()
    consolidate(ROOT)
    objects=descendants(ROOT)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=ROOT
    bpy.context.view_layer.update()
    triangles=0
    for o in objects:
        if o.type=='MESH':
            o.data.calc_loop_triangles()
            triangles+=len(o.data.loop_triangles)
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT/(KIND+'.glb')),export_format='GLB',use_selection=True,
        export_yup=True,export_extras=True,export_materials='EXPORT',export_animations=False)
    MANIFEST[KIND]={'footprint':[width,depth],'height':height,'terminals':TERMINALS,
        'triangles':triangles,'mesh_count':sum(o.type=='MESH' for o in objects),
        'moving_parts':[o.name for o in objects if any(s in o.name for s in ['KnifePivot','Slider','NeedlePivot']) and o.type=='EMPTY']}
    print('MODEL',KIND,MANIFEST[KIND])
    # Arrange editable sources on a gallery grid after local-origin export.
    index=list(SPECS).index(KIND)
    ROOT.location=(index%4*.34,index//4*.32,0)

(OUTPUT/'manifest.json').write_text(json.dumps(MANIFEST,indent=2)+'\n')
source = OUTPUT.parents[1] / 'tools/model_sources'
source.mkdir(parents=True, exist_ok=True)
(source / '.gdignore').touch()
bpy.ops.wm.save_as_mainfile(filepath=str(source/'equipment_library.blend'))
